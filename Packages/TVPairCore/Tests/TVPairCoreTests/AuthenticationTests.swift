import XCTest
@testable import TVPairCore

final class AuthenticationTests: XCTestCase {
    func testPairingProof() throws {
        let server = try SRPServerSession(pin: "123456")
        let client = try SRPSession(pin: "123456", serverPublic: server.publicKey, salt: server.salt)
        let result = try server.process(clientPublic: client.publicKey, clientProof: client.proof)
        XCTAssertEqual(result.key, client.key)
        XCTAssertTrue(client.verify(result.proof))
        XCTAssertFalse(client.verify(Data(repeating: 0, count: 64)))
    }

    func testWrongCodeRejected() throws {
        let server = try SRPServerSession(pin: "123456")
        let client = try SRPSession(pin: "123457", serverPublic: server.publicKey, salt: server.salt)
        XCTAssertThrowsError(try server.process(clientPublic: client.publicKey, clientProof: client.proof))
    }

    func testRejectsMalformedChallenge() {
        XCTAssertThrowsError(try SRPSession(pin: "123456", serverPublic: Data([0]), salt: Data([1])))
        XCTAssertThrowsError(try SRPServerSession(pin: "123"))
    }
}
