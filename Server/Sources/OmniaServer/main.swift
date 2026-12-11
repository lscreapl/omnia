import Foundation
import OmniaServerCore

let config = ServerConfig.fromEnvironment()
print("Omnia server: http://\(config.host):\(config.port), данные в \(config.dataDirectory.path)\(config.token == nil ? ", без токена" : ", с токеном")")
let app = try buildApplication(config: config)
try await app.runService()
