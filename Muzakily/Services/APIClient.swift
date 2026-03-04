import Foundation

actor APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder: JSONDecoder

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)

        self.decoder = JSONDecoder()
    }

    // MARK: - Base URL

    var baseURL: String {
        KeychainHelper.shared.getBaseURL() ?? APIConfig.baseURL
    }

    // MARK: - Generic Request

    func request<T: Decodable>(
        endpoint: String,
        method: HTTPMethod = .get,
        body: Encodable? = nil,
        queryItems: [URLQueryItem]? = nil,
        requiresAuth: Bool = true
    ) async throws -> T {
        guard var urlComponents = URLComponents(string: baseURL + endpoint) else {
            throw NetworkError.invalidURL
        }

        if let queryItems = queryItems, !queryItems.isEmpty {
            urlComponents.queryItems = queryItems
        }

        guard let url = urlComponents.url else {
            throw NetworkError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue(APIConfig.applicationJSON, forHTTPHeaderField: APIConfig.accept)

        if requiresAuth {
            guard let token = KeychainHelper.shared.getToken() else {
                throw NetworkError.unauthorized
            }
            request.setValue("\(APIConfig.bearerPrefix)\(token)", forHTTPHeaderField: APIConfig.authHeader)
        }

        if let body = body {
            request.setValue(APIConfig.applicationJSON, forHTTPHeaderField: APIConfig.contentType)
            let encoder = JSONEncoder()
            request.httpBody = try encoder.encode(body)
        }

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.noData
            }

            switch httpResponse.statusCode {
            case 200...299:
                do {
                    return try decoder.decode(T.self, from: data)
                } catch {
                    await ErrorLogManager.shared.logDecodingError(error, endpoint: endpoint)
                    throw NetworkError.decodingError(error)
                }
            case 401:
                await AuthManager.shared.handleUnauthorized()
                throw NetworkError.unauthorized
            case 400...499:
                let errorMessage = try? decoder.decode(APIError.self, from: data)
                let message = errorMessage?.message ?? "Client error"
                await ErrorLogManager.shared.log("HTTP \(httpResponse.statusCode): \(message)", details: endpoint, source: "Network")
                throw NetworkError.serverError(httpResponse.statusCode, errorMessage?.message)
            case 500...599:
                let errorMessage = try? decoder.decode(APIError.self, from: data)
                let message = errorMessage?.message ?? "Server error"
                await ErrorLogManager.shared.log("HTTP \(httpResponse.statusCode): \(message)", details: endpoint, source: "Network")
                throw NetworkError.serverError(httpResponse.statusCode, errorMessage?.message)
            default:
                throw NetworkError.serverError(httpResponse.statusCode, nil)
            }
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.networkError(error)
        }
    }

    // MARK: - Void Request (for DELETE, etc.)

    func requestVoid(
        endpoint: String,
        method: HTTPMethod = .delete,
        body: Encodable? = nil,
        requiresAuth: Bool = true
    ) async throws {
        guard let url = URL(string: baseURL + endpoint) else {
            throw NetworkError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue(APIConfig.applicationJSON, forHTTPHeaderField: APIConfig.accept)

        if requiresAuth {
            guard let token = KeychainHelper.shared.getToken() else {
                throw NetworkError.unauthorized
            }
            request.setValue("\(APIConfig.bearerPrefix)\(token)", forHTTPHeaderField: APIConfig.authHeader)
        }

        if let body = body {
            request.setValue(APIConfig.applicationJSON, forHTTPHeaderField: APIConfig.contentType)
            let encoder = JSONEncoder()
            request.httpBody = try encoder.encode(body)
        }

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.noData
            }

            switch httpResponse.statusCode {
            case 200...299:
                return
            case 401:
                await AuthManager.shared.handleUnauthorized()
                throw NetworkError.unauthorized
            default:
                let errorMessage = try? decoder.decode(APIError.self, from: data)
                throw NetworkError.serverError(httpResponse.statusCode, errorMessage?.message)
            }
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.networkError(error)
        }
    }

    // MARK: - Stream URL

    func getStreamURL(for songId: String, format: AudioFormat? = nil, bitrate: AudioBitrate? = nil) async throws -> URL {
        var queryItems: [URLQueryItem]?

        if let format = format, format != .original {
            queryItems = [
                URLQueryItem(name: "format", value: format.rawValue),
                URLQueryItem(name: "bitrate", value: String((bitrate ?? .high).rawValue))
            ]
        }

        let response: StreamResponse = try await request(
            endpoint: APIConfig.Endpoints.songStream(songId),
            queryItems: queryItems
        )
        guard let url = URL(string: response.url) else {
            throw NetworkError.invalidURL
        }
        return url
    }

    // MARK: - Play Tracking

    func recordPlay(songId: String) async {
        struct RecordPlayRequest: Encodable {
            let song_id: String
        }

        do {
            try await requestVoid(
                endpoint: APIConfig.Endpoints.recordPlay,
                method: .post,
                body: RecordPlayRequest(song_id: songId)
            )
        } catch {
            // Fire-and-forget - don't interrupt playback for tracking failures
            #if DEBUG
            print("Failed to record play for song \(songId): \(error)")
            #endif
        }
    }

    // MARK: - Image URL with Auth

    func getAuthenticatedImageURL(for endpoint: String) -> URL? {
        guard var urlComponents = URLComponents(string: baseURL + endpoint) else { return nil }

        if let token = KeychainHelper.shared.getToken() {
            urlComponents.queryItems = [URLQueryItem(name: "token", value: token)]
        }

        return urlComponents.url
    }
}

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}
