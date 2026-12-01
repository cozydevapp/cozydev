import Foundation

/// How the world feed asks the net: an answer is at most `limit` bytes (the task is cancelled the moment it
/// passes), nothing is kept on disk (an ephemeral session with no URL cache), and offline makes no request.
/// `done` comes on a background queue, with the body of a 200, or nil for anything else.
public final class WorldFetch: Sendable {
    /// About 37 times the largest real answer the tests hold.
    public static let longestAnswer = 1 << 20

    private let offline: Bool
    private let session: URLSession
    private let counting: Counting

    public init(
        offline: Bool, configuration: URLSessionConfiguration = .ephemeral, limit: Int = WorldFetch.longestAnswer
    ) {
        self.offline = offline
        let configuration = configuration.copy() as! URLSessionConfiguration
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        let counting = Counting(limit: limit)
        self.counting = counting
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
        session = URLSession(configuration: configuration, delegate: counting, delegateQueue: queue)
    }

    public func get(_ url: URL, done: @escaping @Sendable (Data?) -> Void) {
        guard !offline else { return done(nil) }
        let task = session.dataTask(with: url)
        counting.begin(task, done: done)
        task.resume()
    }

    /// The bytes of each task so far, by task: one count per task, not one for the session.
    private final class Counting: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private struct Answer {
            var body = Data()
            var ok = false
            let done: @Sendable (Data?) -> Void
        }
        private let limit: Int
        private let lock = NSLock()
        private var answers: [Int: Answer] = [:]

        init(limit: Int) { self.limit = limit }

        func begin(_ task: URLSessionTask, done: @escaping @Sendable (Data?) -> Void) {
            lock.withLock { answers[task.taskIdentifier] = Answer(done: done) }
        }

        func urlSession(
            _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
            completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
        ) {
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            lock.withLock { answers[dataTask.taskIdentifier]?.ok = ok }
            completionHandler(ok ? .allow : .cancel)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            let tooMuch: Bool = lock.withLock {
                guard var answer = answers[dataTask.taskIdentifier] else { return false }
                answer.body.append(data)
                answers[dataTask.taskIdentifier] = answer
                return answer.body.count > limit
            }
            if tooMuch { dataTask.cancel() }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            guard let answer = lock.withLock({ answers.removeValue(forKey: task.taskIdentifier) }) else { return }
            let fits = answer.body.count <= limit
            answer.done(error == nil && answer.ok && fits ? answer.body : nil)
        }
    }
}
