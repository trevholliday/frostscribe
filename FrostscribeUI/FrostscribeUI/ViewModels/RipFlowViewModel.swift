import Foundation
import FrostscribeCore

@MainActor
@Observable
final class RipFlowCoordinator {

    private(set) var phase: Phase = .idle
    private(set) var steps = ScanSteps()
    private(set) var scanMessage = ""
    private(set) var scanStartedAt: Date?
    private(set) var expectedScanSeconds: Double?

    private(set) var scan: DiscScanResult?
    private(set) var identification: DiscIdentification?
    private(set) var plan: DiscPlan?
    var selection: Set<Int> = []
    private(set) var saveChoices: [Int: SaveChoice] = [:]
    private(set) var bonusNames: [Int: String] = [:]
    private(set) var ownedBonusNames: Set<String> = []
    /// Return finishes typing a name. It must not also press Rip.
    var editingBonusID: Int?
    var excludedAudioTracks: Set<Int> = []

    var isTV = false { didSet { if oldValue != isTV { identityChanged() } } }
    var season = 1 { didSet { if oldValue != season { seasonChanged() } } }
    var startEpisode = 1 { didSet { if oldValue != startEpisode { replan(keepSelection: true) } } }

    private(set) var libraryCopies: [LibraryCopy] = []

    var lastDiscKey: String?
    private(set) var isRepeatDisc = false

    private(set) var searchResults: [TMDBClient.SearchResult] = []
    private(set) var isSearching = false

    private(set) var jobs: [RipQueueJob] = []
    private(set) var ripProgress = 0
    private(set) var ripMessage = ""
    private(set) var ripSecondsLeft: Double?
    private(set) var mediaDetails: MediaDetails?
    private(set) var backdropURLs: [URL] = []
    private(set) var episodeDetails: [String: TMDBClient.Episode] = [:]

    private let configLoader: any ConfigLoading
    private let ripQueue: any RipQueueManaging
    private let makeMKVFactory: @Sendable (String) -> any MakeMKVRunning
    private let tmdbFactory: @Sendable (String) -> any TMDBSearching

    private var config = Config()
    private var task: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var libraryTask: Task<Void, Never>?
    private var jobIds: [String] = []
    private var titleSeconds: [Int: Double] = [:]
    private var jobSeconds: [String: Double] = [:]
    @ObservationIgnored private var suppressReplan = false

    var isTMDBConfigured: Bool { !config.tmdbApiKey.isEmpty }

    var selectsAudioTracks: Bool { config.selectAudioTracks }

    var isRipping: Bool { phase == .ripping }

    var canAbort: Bool {
        switch phase {
        case .scanning, .review, .ripping: true
        default: false
        }
    }

    var episodeNumbers: [Int: Int] {
        guard isTV, let plan else { return [:] }
        var numbers: [Int: Int] = [:]
        if plan.source == .discDB {
            for item in plan.items where item.role == .episode && bonusKind(for: item) == nil { numbers[item.id] = item.episode }
            var next = (numbers.values.max() ?? startEpisode - 1) + 1
            for item in plan.items where selection.contains(item.id) && numbers[item.id] == nil && bonusKind(for: item) == nil {
                numbers[item.id] = next
                next += 1
            }
            return numbers
        }
        let owned = Set(libraryCopies.compactMap(\.episode))
        var next = startEpisode
        for item in plan.items where bonusKind(for: item) == nil && (selection.contains(item.id)
            || (item.role == .episode && item.episode.map(owned.contains) == true)) {
            numbers[item.id] = next
            next += 1
        }
        return numbers
    }

    var queuedItems: [DiscPlan.Item] {
        guard let plan else { return [] }
        let chosen = plan.items.filter { selection.contains($0.id) }.map(resolved)
        // Bonus features go last, so the episodes or movie are ready first.
        let ordered = chosen.filter { $0.bonus == nil } + chosen.filter { $0.bonus != nil }
        guard isTV else { return ordered }
        let numbers = episodeNumbers
        return ordered.map { item in
            var item = item
            guard item.bonus == nil else {
                item.season = season
                return item
            }
            item.season = item.role == .episode && plan.source == .discDB ? item.season ?? season : season
            item.episode = numbers[item.id]
            return item
        }
    }

    var redundantCount: Int {
        (plan?.items ?? []).filter { isRedundant($0) }.count
    }

    var upgradeCount: Int {
        guard let scan else { return 0 }
        return (plan?.items ?? []).filter { libraryCopy(for: $0)?.isWorthReplacing(with: scan.discType) == true }.count
    }

    var selectionSeconds: Double? {
        let items = queuedItems
        guard !items.isEmpty else { return nil }
        return items.compactMap { titleSeconds[$0.id] }.reduce(0, +)
    }

    /// The picker applies to the episodes or movie. Bonus features keep all their audio.
    var audioTracks: [AudioTrack] { queuedItems.first { $0.bonus == nil }?.title.audioTracks ?? [] }

    var overallProgress: Double {
        guard !jobs.isEmpty else { return 0 }
        let finished = jobs.filter { $0.status == .done }.count
        let active = jobs.contains { $0.status == .ripping } ? Double(ripProgress) / 100 : 0
        return min((Double(finished) + active) / Double(jobs.count), 1)
    }

    // MARK: - Init

    init(
        configLoader: any ConfigLoading = ConfigManager(),
        ripQueue: any RipQueueManaging = RipQueueManager(appSupportURL: ConfigManager.appSupportURL),
        makeMKVFactory: @escaping @Sendable (String) -> any MakeMKVRunning = { MakeMKVRunner(binPath: $0) },
        tmdbFactory: @escaping @Sendable (String) -> any TMDBSearching = { TMDBClient(apiKey: $0) }
    ) {
        self.configLoader = configLoader
        self.ripQueue = ripQueue
        self.makeMKVFactory = makeMKVFactory
        self.tmdbFactory = tmdbFactory
    }
}

// MARK: - Child Types

extension RipFlowCoordinator {
    enum Phase: Equatable {
        case idle
        case scanning
        case review
        case ripping
        case done(String)
        case error(String)
    }

    /// How the user asked for a title to be saved, when it differs from the plan.
    enum SaveChoice: Hashable {
        case main
        case bonus(BonusKind)
    }

    enum StepState: Equatable {
        case waiting
        case working
        case done(String)
        case missed(String)
    }

    struct ScanSteps: Equatable {
        var read: StepState = .waiting
        var fingerprint: StepState = .waiting
        var lookup: StepState = .waiting
    }
}

// MARK: - Flow

extension RipFlowCoordinator {
    func resumeIfRipping() {
        guard phase == .idle,
              let active = try? ripQueue.read().filter(\.isActive),
              let first = active.first else { return }
        config = (try? configLoader.load()) ?? Config()
        jobIds = active.map(\.id)
        jobs = active
        identification = DiscIdentification(
            title: first.encodeTitle, year: "", isTV: first.mediaType == RipJob.MediaType.tvshow.rawValue,
            tmdbId: first.tmdbId
        )
        phase = .ripping
        task = Task { await pollRips() }
        loadArtwork()
    }

    func repeatDiscInserted() {
        isRepeatDisc = true
    }

    func discInserted() {
        switch phase {
        case .idle, .done, .error:
            let hasActiveJobs = (try? ripQueue.read().contains(where: \.isActive)) ?? false
            guard !hasActiveJobs else { return }
            reset()
            startScan()
        default:
            return
        }
    }

    func startScan() {
        guard phase == .idle else { return }
        phase = .scanning
        steps = ScanSteps(read: .working, fingerprint: .working, lookup: .waiting)
        scanStartedAt = .now
        task = Task { await scanAndIdentify() }
    }

    func present(scan: DiscScanResult, identification: DiscIdentification) {
        config = (try? configLoader.load()) ?? config
        self.scan = scan
        self.identification = identification
        let estimator = Self.ripEstimator
        titleSeconds = Dictionary(
            scan.titles.map { ($0.number, estimator.estimate(discType: scan.discType, sizeBytes: $0.sizeBytes).seconds) },
            uniquingKeysWith: { first, _ in first }
        )
        withoutReplanning {
            isTV = identification.isTV
            season = identification.season
            startEpisode = identification.startEpisode
        }
        replan(keepSelection: false)
        refreshSeason()
        phase = .review
    }

    func queue() {
        guard let scan, let identification, !queuedItems.isEmpty else { return }
        let tracks = audioTracks.indices.map { $0 + 1 }.filter { !excludedAudioTracks.contains($0) }
        let useTracks = selectsAudioTracks && !excludedAudioTracks.isEmpty && !tracks.isEmpty
        let newJobs = RipQueueJob.jobs(
            for: queuedItems, identification: identification, scan: scan, config: config,
            audioTracks: useTracks ? tracks : nil,
            isTaken: takenCheck()
        )
        do {
            for job in newJobs { try ripQueue.add(job) }
        } catch {
            phase = .error("Couldn't queue the rip: \(error.localizedDescription)")
            return
        }
        recordSelection()
        Worker.kick()
        Task {
            lastDiscKey = await Task.detached { DiscVolume.mounted()?.identityKey }.value
        }
        jobIds = newJobs.map(\.id)
        jobs = newJobs
        phase = .ripping
        task = Task { await pollRips() }
        loadArtwork()
    }

    func reset() {
        if phase == .ripping {
            for id in jobIds { try? ripQueue.markCancelled(id: id) }
        }
        task?.cancel()
        searchTask?.cancel()
        libraryTask?.cancel()
        task = nil
        searchTask = nil
        libraryTask = nil
        libraryCopies = []
        isRepeatDisc = false
        phase = .idle
        steps = ScanSteps()
        scanMessage = ""
        scanStartedAt = nil
        expectedScanSeconds = nil
        scan = nil
        identification = nil
        plan = nil
        selection = []
        saveChoices = [:]
        bonusNames = [:]
        ownedBonusNames = []
        editingBonusID = nil
        excludedAudioTracks = []
        searchResults = []
        isSearching = false
        jobs = []
        jobIds = []
        ripProgress = 0
        ripMessage = ""
        ripSecondsLeft = nil
        titleSeconds = [:]
        jobSeconds = [:]
        mediaDetails = nil
        backdropURLs = []
        episodeDetails = [:]
    }

    /// Stop the rip in progress, eject the disc, and return to idle.
    /// Cancel during a scan or review calls `reset()` and leaves the disc in.
    func abortRip() async {
        guard phase == .ripping else { return }
        FunSound.playIfEnabled()
        reset()
        await eject()
    }

    func renumber(_ job: RipQueueJob, season: Int, episode: Int) throws {
        try ripQueue.renumber(id: job.id, season: season, episode: episode)
        if let all = try? ripQueue.read() {
            jobs = jobIds.compactMap { id in all.first { $0.id == id } }
        }
        loadEpisodeDetails()
    }

    func episode(for job: RipQueueJob) -> TMDBClient.Episode? {
        job.episode.flatMap { episodeDetails[$0] }
    }

    func ejectDisc() async {
        FunSound.playIfEnabled()
        await eject()
    }

    private func eject() async {
        await Task.detached { _ = DiscEjector().eject() }.value
    }
}

// MARK: - Review editing

extension RipFlowCoordinator {
    func libraryCopy(for item: DiscPlan.Item) -> LibraryCopy? {
        guard !libraryCopies.isEmpty, bonusKind(for: item) == nil, item.role != .playAll, item.role != .duplicate else { return nil }
        var item = item
        if isTV { item.episode = episodeNumbers[item.id] }
        return Library.copy(of: item, isTV: isTV, in: libraryCopies)
    }

    func isRedundant(_ item: DiscPlan.Item) -> Bool {
        guard let scan, let copy = libraryCopy(for: item) else { return false }
        return !copy.isWorthReplacing(with: scan.discType)
    }

    func toggle(_ item: DiscPlan.Item) {
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }

    /// Nil means the title is saved as an episode or movie.
    func bonusKind(for item: DiscPlan.Item) -> BonusKind? {
        switch saveChoices[item.id] {
        case .main: nil
        case .bonus(let kind): kind
        case nil: item.bonus
        }
    }

    func setSaveChoice(_ choice: SaveChoice, for item: DiscPlan.Item) {
        saveChoices[item.id] = choice
        selection.insert(item.id)
    }

    func bonusName(for item: DiscPlan.Item) -> String {
        bonusNames[item.id] ?? item.name ?? ""
    }

    func setBonusName(_ name: String, for item: DiscPlan.Item) {
        bonusNames[item.id] = name
    }

    func savedBonusName(for item: DiscPlan.Item) -> String {
        guard let identification else { return "" }
        return RipQueueJob.bonusName(for: resolved(item), identification: identification)
    }

    func ownsBonus(_ item: DiscPlan.Item) -> Bool {
        !ownedBonusNames.isEmpty && ownedBonusNames.contains(savedBonusName(for: item).lowercased())
    }

    /// Ads for other shows are left out. A trailer counts when it's for this title, or doesn't name another one.
    func isPromo(_ item: DiscPlan.Item) -> Bool {
        guard saveChoices[item.id] == nil, item.bonus == .trailer, let name = item.name else { return false }
        return !["trailer", "teaser", identification?.title ?? "trailer"].contains { name.localizedCaseInsensitiveContains($0) }
    }

    func search(_ query: String, tv: Bool?) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard isTMDBConfigured, !trimmed.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }
        isSearching = true
        let tmdb = tmdbFactory(config.tmdbApiKey)
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let results = (try? await tmdb.searchMulti(query: trimmed)) ?? []
            guard !Task.isCancelled else { return }
            let filtered = tv.map { wantTV in results.filter { ($0.mediaType == .tv) == wantTV } } ?? results
            searchResults = filtered.isEmpty ? results : filtered
            isSearching = false
        }
    }

    func choose(_ result: TMDBClient.SearchResult) {
        guard var id = identification else { return }
        let keepsMatch = id.discDBMatch?.tmdbId == result.id
        id.title = result.title
        id.year = result.year
        id.tmdbId = result.id
        id.posterURL = result.posterURL
        id.backdropURL = result.backdropURL
        id.confidence = keepsMatch ? .exact : .likely
        id.discDBMatch = keepsMatch ? id.discDBMatch : nil
        id.episodeNames = [:]
        identification = id
        isTV = result.mediaType == .tv
        identityChanged()
    }

    func enterManually(title: String, year: String, tv: Bool) {
        guard var id = identification else { return }
        id.title = title.trimmingCharacters(in: .whitespaces)
        id.year = year
        id.tmdbId = nil
        id.posterURL = nil
        id.backdropURL = nil
        id.confidence = .likely
        id.discDBMatch = nil
        id.episodeNames = [:]
        identification = id
        isTV = tv
        identityChanged()
    }
}

// MARK: - Private

private extension RipFlowCoordinator {
    func resolved(_ item: DiscPlan.Item) -> DiscPlan.Item {
        var item = item
        item.bonus = bonusKind(for: item)
        if item.bonus != nil, let name = bonusNames[item.id] { item.name = name }
        return item
    }

    /// Bonus names can repeat between discs. Never overwrite a saved file or one still waiting to encode.
    func takenCheck() -> (RipQueueJob) -> Bool {
        let past = ((try? ripQueue.read()) ?? []).filter { $0.status != .error && $0.status != .cancelled }
        let labels = Set(past.map { $0.jobLabel.lowercased() })
        return { labels.contains($0.jobLabel.lowercased()) || FileManager.default.fileExists(atPath: $0.outputPath) }
    }

    var identifier: DiscIdentifier {
        let queue = ripQueue
        return DiscIdentifier(
            tmdb: tmdbFactory(config.tmdbApiKey),
            config: config,
            queuedJobs: { (try? queue.read()) ?? [] }
        )
    }

    func scanAndIdentify() async {
        do {
            config = try configLoader.load()
        } catch {
            phase = .error("Frostscribe isn't set up yet. Run frostscribe init in Terminal, or fill in Settings.")
            return
        }
        let identifier = identifier
        let started = scanStartedAt
        let history = ScanHistoryStore(appSupportURL: ConfigManager.appSupportURL)
        let fingerprintTask = Task.detached { await identifier.fingerprint() }
        // These finish long before MakeMKV does, so show them as they arrive.
        Task {
            let expected = await Task.detached {
                await DiscVolume.waitForMount().flatMap { history.expectedSeconds(isBluray: $0.isBluray) }
            }.value
            if isScanning(since: started) { expectedScanSeconds = expected }
        }
        Task {
            let fingerprint = await fingerprintTask.value
            if isScanning(since: started) { showFingerprint(fingerprint) }
        }

        let scanResult: DiscScanResult
        do {
            let runner = makeMKVFactory(config.makemkvBin)
            scanResult = try await runner.scan { [weak self] line in
                let text: String
                switch MakeMKVParser.parse(line) {
                case .message(let message), .progressTitle(let message): text = message
                default: return
                }
                guard !text.isEmpty else { return }
                Task { @MainActor in self?.scanMessage = text }
            }
        } catch is CancellationError {
            return
        } catch {
            phase = .error("The disc couldn't be read: \(error.localizedDescription)")
            return
        }
        guard !Task.isCancelled else { return }
        guard !scanResult.titles.isEmpty else {
            phase = .error("No titles found. Is a video disc in the drive?")
            return
        }
        steps.read = .done("\(scanResult.titles.count) titles")
        if let started {
            try? history.record(seconds: Date.now.timeIntervalSince(started), isBluray: scanResult.discType.isBluray)
        }

        let fingerprint = await fingerprintTask.value
        guard !Task.isCancelled else { return }
        showFingerprint(fingerprint)
        steps.lookup = .working

        let result = await identifier.identify(scan: scanResult, fingerprint: fingerprint)
        guard !Task.isCancelled else { return }
        steps.lookup = result.tmdbId != nil ? .done(result.title) : .missed("No match")
        present(scan: scanResult, identification: result)
    }

    static var ripEstimator: RipEstimator {
        RipEstimator(store: RipHistoryStore(appSupportURL: ConfigManager.appSupportURL))
    }

    /// False once the scan that started at `date` was cancelled or replaced.
    func isScanning(since date: Date?) -> Bool {
        phase == .scanning && scanStartedAt == date
    }

    func showFingerprint(_ fingerprint: DiscIdentifier.Fingerprint?) {
        steps.fingerprint = if let match = fingerprint?.match {
            .done(match.title)
        } else {
            .missed(fingerprint == nil ? "Disc not mounted" : "Not listed")
        }
    }

    func updateRipSecondsLeft() {
        let missing = jobs.filter { jobSeconds[$0.id] == nil }
        if !missing.isEmpty {
            let estimator = Self.ripEstimator
            for job in missing {
                let type = DiscType(rawValue: job.discType) ?? .unknown
                jobSeconds[job.id] = estimator.estimate(discType: type, sizeBytes: job.titleSizeBytes).seconds
            }
        }
        ripSecondsLeft = TimeLeft.seconds(for: jobs, estimates: jobSeconds, activeProgress: ripProgress)
    }

    func identityChanged() {
        guard identification != nil, !suppressReplan else { return }
        identification?.isTV = isTV
        replan(keepSelection: false)
        refreshSeason()
    }

    func seasonChanged() {
        guard !suppressReplan else { return }
        identification?.season = season
        replan(keepSelection: true)
        refreshSeason()
    }

    func refreshSeason() {
        guard var id = identification else { return }
        id.isTV = isTV
        id.season = season
        let identifier = identifier
        let config = config
        libraryCopies = []
        ownedBonusNames = []
        libraryTask?.cancel()
        libraryTask = Task { [id] in
            var id = id
            if id.isTV { await identifier.fillSeason(&id) }
            let copies = await Library.copies(of: id, season: id.season, config: config)
            let bonuses = await Library.bonusNames(of: id, season: id.season, config: config)
            guard !Task.isCancelled, identification?.title == id.title, season == id.season, isTV == id.isTV else { return }
            if id.isTV {
                identification?.episodeNames = id.episodeNames
                identification?.isNumberingKnown = id.isNumberingKnown
                startEpisode = id.startEpisode
            }
            ownedBonusNames = bonuses
            applyLibrary(copies)
        }
    }

    func applyLibrary(_ copies: [LibraryCopy]) {
        libraryCopies = copies
        guard let plan else { return }
        if isTV, plan.source == .rules, identification?.catalogStartEpisode == nil {
            let episodes = plan.items.filter { $0.role == .episode }.map(\.title)
            if let start = Library.alignedStart(of: episodes, in: copies) {
                startEpisode = start
                identification?.isNumberingKnown = true
            }
        }
        for item in self.plan?.items ?? [] where isRedundant(item) {
            selection.remove(item.id)
        }
    }

    func replan(keepSelection: Bool) {
        guard let scan, identification != nil, !suppressReplan else { return }
        let match = identification?.discDBMatch.flatMap { $0.isSeries == isTV ? $0 : nil }
        plan = DiscPlanner.plan(
            titles: scan.titles, discType: scan.discType, isTV: isTV,
            season: season, startEpisode: startEpisode, match: match
        )
        if !keepSelection {
            selection = Set(plan?.wanted.map(\.id) ?? [])
            saveChoices = [:]
        }
    }

    func withoutReplanning(_ body: () -> Void) {
        suppressReplan = true
        body()
        suppressReplan = false
    }

    func recordSelection() {
        guard let scan, !isTV else { return }
        let chosen = queuedItems.map(\.title)
        Task.detached {
            let store = TitleSelectionStore(appSupportURL: ConfigManager.appSupportURL)
            for title in chosen {
                store.record(selected: title, allTitles: scan.titles, discType: scan.discType,
                             mediaType: .movie, discName: scan.discName)
            }
        }
    }

    func loadArtwork() {
        guard let id = identification, let tmdbId = id.tmdbId, isTMDBConfigured else { return }
        let tmdb = tmdbFactory(config.tmdbApiKey)
        let type: TMDBClient.MediaType = id.isTV ? .tv : .movie
        Task {
            async let backdrops = tmdb.backdrops(id: tmdbId, mediaType: type)
            async let details = tmdb.details(id: tmdbId, mediaType: type)
            backdropURLs = (try? await backdrops) ?? [id.backdropURL].compactMap { $0 }
            mediaDetails = try? await details
            if identification?.tmdbId == tmdbId {
                if identification?.posterURL == nil { identification?.posterURL = mediaDetails?.posterURL }
                if identification?.year.isEmpty == true { identification?.year = mediaDetails?.year ?? "" }
            }
        }
        loadEpisodeDetails()
    }

    /// Stills, descriptions, and guest stars for every season the queued jobs belong to.
    func loadEpisodeDetails() {
        guard let id = identification, id.isTV, let tmdbId = id.tmdbId, isTMDBConfigured else { return }
        let missing = jobs.compactMap(\.episode).filter { episodeDetails[$0] == nil }
        let tmdb = tmdbFactory(config.tmdbApiKey)
        for season in Set(missing.compactMap { EpisodeCode.parse($0)?.season }) {
            Task {
                let episodes = (try? await tmdb.episodes(tvId: tmdbId, season: season)) ?? []
                guard identification?.tmdbId == tmdbId else { return }
                for episode in episodes {
                    episodeDetails[EpisodeCode.formatted(season: season, episode: episode.number)] = episode
                }
            }
        }
    }

    func pollRips() async {
        let status = StatusManager(appSupportURL: ConfigManager.appSupportURL)
        let queue = ripQueue
        while !Task.isCancelled {
            // The queue file holds every past rip, so read it off the main thread.
            let (file, all) = await Task.detached { (try? status.read(), try? queue.read()) }.value
            guard !Task.isCancelled else { return }
            if let file, file.status == .ripping, let current = file.currentJob {
                var progress = Int(current.progress.replacing("%", with: "")) ?? 0
                if let item = current.currentItem, item.hasPrefix("Copy complete") { progress = 100 }
                if progress != ripProgress { ripProgress = progress }
                if let item = current.currentItem, !item.isEmpty, item != ripMessage { ripMessage = item }
            }
            if let all {
                let latest = jobIds.compactMap { id in all.last { $0.id == id } }
                if latest != jobs { jobs = latest }
                updateRipSecondsLeft()
                if !jobs.isEmpty, jobs.allSatisfy({ !$0.isActive }) {
                    let failed = jobs.filter { $0.status == .error }
                    if let failure = failed.first, failed.count == jobs.count {
                        phase = .error(failure.errorMessage ?? "The rip failed.")
                    } else {
                        let noun = jobs.allSatisfy { EpisodeCode.isCode($0.episode) } ? "episode" : "title"
                        let count = jobs.count - failed.count
                        phase = .done("\(count) \(noun)\(count == 1 ? "" : "s") ripped and queued for encoding")
                    }
                    return
                }
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

typealias RipFlowViewModel = RipFlowCoordinator
