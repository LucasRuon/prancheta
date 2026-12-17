// Testes da lógica pura da Prancheta (sem interface).
// Rodar: ./Tests/run.sh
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

print(failures == 0 ? "\nTodos os testes passaram" : "\n\(failures) falha(s)")
exit(failures == 0 ? 0 : 1)
