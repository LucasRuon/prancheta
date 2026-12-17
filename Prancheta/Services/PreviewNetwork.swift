import Foundation
import Network

/// WebKit's navigation policy does not see all subresources. The
/// session therefore uses a local CONNECT filter, exclusive to the preview with no direct egress.
/// TLS remains between WebKit and the site. No content inspection occurs.
final class PreviewNetwork {
    private let listener: NWListener
    private let resolve: @Sendable (String) -> [NWEndpoint.Host]
    private let connectTo: (NWEndpoint.Host) -> NWConnection?
    private let password = UUID().uuidString
    private var pending: CheckedContinuation<ProxyConfiguration, Error>?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var closed = false

    init(resolve: @escaping @Sendable (String) -> [NWEndpoint.Host] = PreviewNetwork.addresses,
         connectTo: @escaping (NWEndpoint.Host) -> NWConnection? = {
             NWConnection(host: $0, port: .https, using: .tcp)
         }) throws {
        self.resolve = resolve
        self.connectTo = connectTo
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async throws -> ProxyConfiguration {
        try await withCheckedThrowingContinuation { continuation in
            guard !closed else { continuation.resume(throwing: CancellationError()); return }
            pending = continuation
            listener.newConnectionHandler = { [weak self] client in
                Task { @MainActor in
                    guard let self, !self.closed, self.connections.count < 128 else {
                        client.cancel()
                        return
                    }
                    self.track(client)
                    client.start(queue: .global(qos: .userInitiated))
                    self.receiveRequest(client, Data())
                }
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self, !self.closed else { return }
                    switch state {
                    case .ready:
                        guard let port = self.listener.port else { self.stop(); return }
                        var config = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: .ipv4(.loopback), port: port))
                        config.allowFailover = false
                        config.applyCredential(username: "preview", password: self.password)
                        self.pending?.resume(returning: config)
                        self.pending = nil
                    case .failed, .cancelled, .waiting: self.stop()
                    default: break
                    }
                }
            }
            listener.start(queue: .main)
        }
    }

    func stop() {
        closed = true
        pending?.resume(throwing: CancellationError())
        pending = nil
        listener.cancel()
        for connection in connections.values { connection.cancel() }
        connections.removeAll()
    }

    private func track(_ connection: NWConnection, client: NWConnection? = nil) {
        let id = ObjectIdentifier(connection)
        connections[id] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            Task { @MainActor in
                guard let self, !self.closed, self.connections[id] != nil else { return }
                switch state {
                case .ready:
                    if let client, let connection {
                        Self.connect(client, connection)
                    }
                case .cancelled, .failed, .waiting:
                    self.connections[id] = nil
                    connection?.cancel()
                    client?.cancel()
                default: break
                }
            }
        }
    }

    private func receiveRequest(_ client: NWConnection, _ partial: Data) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, error in
            Task { @MainActor in
                guard let self, !self.closed, let data, !done, error == nil,
                      partial.count + data.count <= 8192 else { client.cancel(); return }
                let request = partial + data
                guard request.suffix(4) == Data("\r\n\r\n".utf8) else {
                    self.receiveRequest(client, request)
                    return
                }
                let lines = String(decoding: request, as: UTF8.self).components(separatedBy: "\r\n")
                let token = Data("preview:\(self.password)".utf8).base64EncodedString()
                guard lines.contains(where: {
                    let parts = $0.split(separator: ":", maxSplits: 1)
                    return parts.count == 2 && parts[0].lowercased() == "proxy-authorization"
                        && parts[1].trimmingCharacters(in: .whitespaces) == "Basic \(token)"
                }) else {
                    Self.reject(client, status: "407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm=\"Preview\"")
                    return
                }
                guard let host = Self.destination(lines[0]) else {
                    Self.reject(client, status: "403 Forbidden")
                    return
                }
                let resolve = self.resolve
                let addresses = await Task.detached { resolve(host) }.value
                // The connection uses the already verified IP, without another resolution.
                guard !self.closed, let ip = addresses.first, addresses.allSatisfy(Self.isPublic),
                      let server = self.connectTo(ip) else {
                    Self.reject(client, status: "403 Forbidden")
                    return
                }
                self.track(server, client: client)
                server.start(queue: .global(qos: .userInitiated))
            }
        }
    }

    private nonisolated static func connect(_ client: NWConnection, _ server: NWConnection) {
        client.send(content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8),
                    completion: .contentProcessed { error in
            guard error == nil else { client.cancel(); server.cancel(); return }
            transfer(client, server)
            transfer(server, client)
        })
    }

    private nonisolated static func reject(_ client: NWConnection, status: String) {
        let reply = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        client.send(content: Data(reply.utf8), completion: .contentProcessed { _ in client.cancel() })
    }

    private nonisolated static func transfer(_ from: NWConnection, _ to: NWConnection) {
        from.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, error in
            guard let data, !data.isEmpty, error == nil else { from.cancel(); to.cancel(); return }
            to.send(content: data, completion: .contentProcessed { error in
                if done || error != nil { from.cancel(); to.cancel() }
                else { transfer(from, to) }
            })
        }
    }

    nonisolated static func destination(_ request: String) -> String? {
        let parts = request.split(separator: " ")
        guard parts.count == 3, parts[0] == "CONNECT", parts[1].hasSuffix(":443") else { return nil }
        let host = String(parts[1].dropLast(4)).lowercased()
        guard host.utf8.count <= 253, host.utf8.allSatisfy({ (97...122).contains($0)
            || (48...57).contains($0) || $0 == 45 || $0 == 46 }),
              !LinkSafety.isLocalHost(host) else { return nil }
        return host
    }

    private nonisolated static func addresses(_ host: String) -> [NWEndpoint.Host] {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var head: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &head) == 0, let head else { return [] }
        defer { freeaddrinfo(head) }
        var cursor: UnsafeMutablePointer<addrinfo>? = head
        var results: [NWEndpoint.Host] = []
        while let entry = cursor?.pointee {
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(entry.ai_addr, entry.ai_addrlen, &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { return [] }
            let ip = NWEndpoint.Host(String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
            results.append(ip)
            cursor = entry.ai_next
        }
        return results
    }

    nonisolated static func isPublic(_ ip: NWEndpoint.Host) -> Bool {
        switch ip {
        case .ipv4(let address):
            let b = address.rawValue
            switch (b[0], b[1], b[2]) {
            case (0, _, _), (10, _, _), (100, 64...127, _), (127, _, _), (169, 254, _),
                 (172, 16...31, _), (192, 0, 0), (192, 0, 2), (192, 88, 99), (192, 168, _),
                 (198, 18...19, _), (198, 51, 100), (203, 0, 113), (224..., _, _): return false
            default: return true
            }
        case .ipv6(let address):
            let b = address.rawValue
            guard (0x20...0x3f).contains(b[0]) else { return false }
            return !b.starts(with: [0x20, 0x02]) && !b.starts(with: [0x20, 0x01, 0x0d, 0xb8])
                && !(b[0] == 0x20 && b[1] == 1 && b[2] < 2)
                && !(b[0] == 0x3f && b[1] & 0xf0 == 0xf0)
        default: return false
        }
    }
}
