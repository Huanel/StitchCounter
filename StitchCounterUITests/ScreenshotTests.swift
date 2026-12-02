import XCTest

/// Genera las capturas para la ficha del App Store.
///
/// No verifica comportamiento: navega a cada pantalla y adjunta la imagen al
/// resultado. Se corre a mano cuando hay que renovar las capturas, con los
/// datos de ejemplo de `StitchCounterUITests/sembrar-capturas.sh` ya cargados
/// en el simulador.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureScreens() throws {
        let app = XCUIApplication()
        app.launch()

        let firstProject = app.staticTexts["Bufanda de invierno"]
        XCTAssertTrue(firstProject.waitForExistence(timeout: 10), "no apareció el primer proyecto")
        capture(named: "01-lista")

        firstProject.tap()

        // Se confirma con un control que solo existe dentro del contador: el
        // listado también muestra los números, así que buscarlos no probaría nada.
        let plus = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Sumar")
        ).firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "no se abrió el contador")
        capture(named: "02-objetivos")

        // La banderita abre el objetivo de ese contador.
        let flag = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Cambiar objetivo")
        ).firstMatch
        XCTAssertTrue(flag.exists, "no está la banderita del objetivo")
        flag.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "no se abrió el objetivo")
        capture(named: "03-objetivo")
        app.alerts.buttons["Cancelar"].tap()

        // Apaisado: los contadores lado a lado y las barritas arriba.
        XCUIDevice.shared.orientation = .landscapeLeft
        let bothVisible = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Sumar")
        )
        XCTAssertTrue(
            bothVisible.element(boundBy: 1).waitForExistence(timeout: 10),
            "en apaisado no se ven dos contadores"
        )
        Thread.sleep(forTimeInterval: 1)
        capture(named: "04-apaisado")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)

        // La vista completa: estado y notas debajo de los contadores.
        app.navigationBars.buttons.firstMatch.tap()
        let secondProject = app.staticTexts["Gorro para Lu"]
        XCTAssertTrue(secondProject.waitForExistence(timeout: 10), "no volvió al listado")
        secondProject.tap()
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "no se abrió el segundo proyecto")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        capture(named: "05-vista-completa")
    }

    private func capture(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
