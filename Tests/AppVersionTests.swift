import Foundation

func runAppVersionTests() {
    section("Versions")

    func newer(_ a: String, than b: String) -> Bool {
        guard let x = AppVersion(a), let y = AppVersion(b) else { return false }
        return x > y
    }

    expect(newer("v1.3.0", than: "1.2.1"), true, "1.3.0 > 1.2.1 (with v)")
    expect(newer("1.2.2", than: "1.2.1"), true, "1.2.2 > 1.2.1")
    expect(newer("2.0", than: "1.9.9"), true, "2.0 > 1.9.9")
    expect(newer("1.10.0", than: "1.9.0"), true, "1.10 > 1.9 (numeric, not text)")
    expect(newer("1.2.1", than: "1.2.1"), false, "equal is not newer")
    expect(newer("1.2", than: "1.2.0"), false, "1.2 = 1.2.0")
    expect(newer("1.2.0", than: "1.2.1"), false, "older")
    expect(AppVersion("1.3.0-beta")?.description ?? "nil", "1.3.0", "ignores -beta suffix")
    expect(AppVersion("abc")?.description ?? "nil", "nil", "invalid text")
    expect(AppVersion("")?.description ?? "nil", "nil", "empty")
}
