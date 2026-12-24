import CoreGraphics
import XCTest
@testable import CalibreCore

final class SecretRedactorTests: XCTestCase {
    func testDetectsCommonSecretsAndPII() {
        // Construct synthetic fixture tokens at runtime to satisfy static secret scanners.
        let aws = "AKIA" + "IOSFODNN7EXAMPLE"
        let gh = "gh" + "p_1a2B3c4D5e6F7g8H9i0J1k2L3m4N5o6P7q8R"
        let openai = "sk" + "-proj-9kL2mQ8vR4xT7wZ1aB3cD5eF"
        let stripe = "rk_" + "live_51AbCdEfGhIjKlMnOpQrStUv"
        let slack = "xox" + "b-1234567890-9876543210-AbCdEfGhIjKlMnOp"
        let jwt = "eyJ" + "hbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IlNvbG9tb24ifQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"

        let sample = [
            "AWS_KEY=\(aws)",
            "GH=\(gh)",
            "OPENAI=\(openai)",
            "STRIPE=\(stripe)",
            "SLACK=\(slack)",
            "JWT=\(jwt)",
            "Authorization: Bearer mF_9.B5f-4.1JqM2x8zQ7wE3r",
            "CARD=4532 0151 1283 0366",
            "EMAIL=solomon@example.com",
            "PHONE=+1 (415) 555-0199"
        ].joined(separator: "\n")

        let matches = SecretRedactor.scan(text: sample, enabledCategories: Set(SecretCategory.allCases))
        let categories = Set(matches.map(\.category))

        XCTAssertTrue(categories.contains(.awsKey))
        XCTAssertTrue(categories.contains(.githubToken))
        XCTAssertTrue(categories.contains(.apiKey))
        XCTAssertTrue(categories.contains(.slackToken))
        XCTAssertTrue(categories.contains(.jwt))
        XCTAssertTrue(categories.contains(.bearerToken))
        XCTAssertTrue(categories.contains(.creditCard))
        XCTAssertTrue(categories.contains(.email))
        XCTAssertTrue(categories.contains(.phone))
    }

    func testDetectsPrivateKeyAndIPv4WhenEnabled() {
        let pem = "-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA\n-----END RSA PRIVATE KEY-----"
        let pemMatches = SecretRedactor.scan(text: pem)
        XCTAssertEqual(pemMatches.first?.category, .privateKey)

        let ipLine = "server=192.168.1.42"
        XCTAssertTrue(SecretRedactor.scan(text: ipLine).isEmpty, "IPv4 is off by default")
        let ipMatches = SecretRedactor.scan(text: ipLine, enabledCategories: [.ipv4])
        XCTAssertEqual(ipMatches.count, 1)
        XCTAssertEqual(ipMatches.first?.category, .ipv4)
    }

    func testDetectsEveryKindOfStripeKey() {
        for prefix in ["sk_live_", "sk_test_", "rk_live_", "rk_test_", "pk_live_", "pk_test_"] {
            let text = SecretRedactor.redactText("key=" + prefix + "4eC39HqLyjWDarjtT1zdp7dc")
            XCTAssertEqual(text, "key=[REDACTED_API_KEY]", prefix)
        }
    }

    func testCoversEveryLineOfAPrivateKeyInAScreenshot() {
        func covered(_ texts: [String]) -> [Bool] {
            let lines = texts.enumerated().map { row, text in
                OCRLine(text: text, boundingBox: CGRect(x: 0.1, y: 0.8 - 0.1 * Double(row), width: 0.6, height: 0.05))
            }
            let findings = SecretRedactor.scan(lines: lines, imageWidth: 1000, imageHeight: 1000)
            return lines.map { line in
                let rect = SecretRedactor.visionRectToPixelRect(line.boundingBox, imageWidth: 1000, imageHeight: 1000)
                return findings.contains { $0.rect.union(rect) == $0.rect }
            }
        }
        let key = ["-----BEGIN RSA PRIVATE KEY-----", "MIIEowIBAAKCAQEAx7Vb2nq", "Qk3TzP0sLmW9yR4uHfE8dC1a"]
        XCTAssertEqual(
            covered(["user = solomon"] + key + ["-----END RSA PRIVATE KEY-----", "port = 8080"]),
            [false, true, true, true, true, false]
        )
        XCTAssertEqual(covered(key), [true, true, true], "the screenshot ends before the key does")
    }

    func testRejectsInvalidLuhnAndLowEntropyDecoys() {
        XCTAssertTrue(SecretRedactor.isValidLuhn("4532 0151 1283 0366"))
        XCTAssertFalse(SecretRedactor.isValidLuhn("4532 0151 1283 0367"))
        XCTAssertFalse(SecretRedactor.isValidLuhn("0000 0000 0000 0000"))

        let decoys = "card=4532 0151 1283 0367 key=sk-aaaaaaaaaaaaaaaaaaaaaaaa"
        let matches = SecretRedactor.scan(text: decoys)
        XCTAssertTrue(matches.isEmpty)
    }

    func testVisionBottomLeftToTopLeftPixelRectConversion() {
        // Box sitting at the very top-left quadrant (Vision y=0.75..0.95 => top-down y=0.05..0.25).
        let normalized = CGRect(x: 0.1, y: 0.75, width: 0.4, height: 0.2)
        let pixelRect = SecretRedactor.visionRectToPixelRect(normalized, imageWidth: 1000, imageHeight: 500)
        XCTAssertEqual(pixelRect.x, 100, accuracy: 0.01)
        XCTAssertEqual(pixelRect.y, 25, accuracy: 0.01)
        XCTAssertEqual(pixelRect.width, 400, accuracy: 0.01)
        XCTAssertEqual(pixelRect.height, 100, accuracy: 0.01)
    }

    func testMergesOverlappingRectsAndFindings() {
        let r1 = PixelRect(x: 10, y: 10, width: 40, height: 20)
        let r2 = PixelRect(x: 45, y: 12, width: 40, height: 20)
        let r3 = PixelRect(x: 200, y: 10, width: 30, height: 20)
        let merged = SecretRedactor.mergeOverlappingRects([r1, r2, r3])
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0].x, 10, accuracy: 0.01)
        XCTAssertEqual(merged[0].maxX, 85, accuracy: 0.01)

        let f1 = RedactionFinding(category: .email, matchedPreview: "a••••@b.com", rawLength: 10, confidence: 0.8, entropy: 2.5, rect: r1, sourceText: "a@b.com")
        let f2 = RedactionFinding(category: .email, matchedPreview: "a••••@b.com", rawLength: 10, confidence: 0.9, entropy: 2.6, rect: r2, sourceText: "a@b.com")
        let mergedFindings = SecretRedactor.mergeOverlappingFindings([f1, f2])
        XCTAssertEqual(mergedFindings.count, 1)
        XCTAssertEqual(mergedFindings[0].confidence, 0.9, accuracy: 0.001)
    }

    func testRedactTextReplacesSecrets() {
        let aws = "AKIA" + "IOSFODNN7EXAMPLE"
        let raw = "Contact solomon@example.com with \(aws)"
        let clean = SecretRedactor.redactText(raw)
        XCTAssertFalse(clean.contains("solomon@example.com"))
        XCTAssertFalse(clean.contains(aws))
        XCTAssertTrue(clean.contains("[REDACTED_EMAIL]"))
        XCTAssertTrue(clean.contains("[REDACTED_AWS_KEY]"))
    }
}
