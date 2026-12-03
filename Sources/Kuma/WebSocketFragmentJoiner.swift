#if canImport(FoundationNetworking)
    import Foundation

    /// Recolle les morceaux d'un message WebSocket, sous Linux uniquement.
    ///
    /// Sur iOS, `URLSessionWebSocketTask.receive()` livre toujours un message
    /// complet. L'implémentation de Foundation pour Linux (libcurl) livre
    /// parfois un long message, comme la liste des sondes, en plusieurs
    /// morceaux. Les paquets Socket.IO se terminant par une valeur JSON, les
    /// morceaux sont accumulés jusqu'à ce que crochets et accolades soient
    /// refermés. Ce code ne sert qu'aux tests sous Linux : l'app ne le compile
    /// pas.
    struct WebSocketFragmentJoiner {
        private var pending = ""

        /// Renvoie le message complet, ou `nil` s'il manque des morceaux.
        mutating func append(_ text: String) -> String? {
            pending += text
            guard Self.isClosed(pending) else { return nil }
            defer { pending = "" }
            return pending
        }

        private static func isClosed(_ text: String) -> Bool {
            var depth = 0
            var inString = false
            var escaped = false
            for byte in text.utf8 {
                if inString {
                    if escaped {
                        escaped = false
                    } else if byte == UInt8(ascii: "\\") {
                        escaped = true
                    } else if byte == UInt8(ascii: "\"") {
                        inString = false
                    }
                    continue
                }
                switch byte {
                case UInt8(ascii: "\""): inString = true
                case UInt8(ascii: "["), UInt8(ascii: "{"): depth += 1
                case UInt8(ascii: "]"), UInt8(ascii: "}"): depth -= 1
                default: break
                }
            }
            return depth <= 0 && !inString
        }
    }
#endif
