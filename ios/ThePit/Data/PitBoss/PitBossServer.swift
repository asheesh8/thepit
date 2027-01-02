import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension Server {
    /// Asks ThePit's server, which holds the AI key. The app never has it.
    func askPitBoss(about kind: String, words: String, session: Session) async throws -> PitBoss.Answer {
        let request = try pitBossRequest(about: kind, words: words, session: session)
        let data: Data
        let status: Int
        do {
            (data, status) = try await send(request)
        } catch {
            throw Failure.unreachable
        }

        switch status {
        case 200: return try readPitBossAnswer(data)
        case 401: throw Failure.refused
        case 429: throw PitBoss.Trouble.doneForToday
        default: throw PitBoss.Trouble.cannotAnswer
        }
    }

    private func pitBossRequest(about kind: String, words: String, session: Session) throws -> URLRequest {
        let url = address.appending(path: "functions/v1/pit-boss")
        // The AI can take a while, so this waits longer than other requests.
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(["about": kind, "words": words])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.access)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func readPitBossAnswer(_ data: Data) throws -> PitBoss.Answer {
        guard let answer = try? JSONDecoder().decode(PitBoss.Answer.self, from: data) else {
            throw PitBoss.Trouble.cannotAnswer
        }
        let hasWords = !answer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasWords else { throw PitBoss.Trouble.cannotAnswer }
        return answer
    }
}
