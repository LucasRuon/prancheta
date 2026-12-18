// Tests for Prancheta's pure logic (without the interface).
// Run: ./Tests/run.sh
import Foundation

runSensitiveDetectorTests()
runLinkCleanerTests()
runSearchQueryTests()
runLinkSafetyTests()
runBackupSafetyTests()
runSealerTests()
runAppVersionTests()
runInstallCheckTests()
runAccessibilityStateTests()
runAppLanguageTests()
runShelfMotionTests()
runPasteKeyTests()
runPasteboardMarkersTests()
runFocusHandoffTests()

print(failures == 0 ? "\nAll tests passed" : "\n\(failures) failure(s)")
exit(failures == 0 ? 0 : 1)
