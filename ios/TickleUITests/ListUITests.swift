import XCTest

/// The list screens, used as a person would, on the space in seed.json.
final class ListUITests: XCTestCase {
  override func setUp() async throws {
    // On iPad a tap selects a reminder rather than editing it in place: IPadUITests covers it.
    guard await UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone only") }
  }




  func testListInteractions() throws {
    let app = launchTickle(open: "list:rappels")
    XCTAssertTrue(element(app, "Appeler maman").waitForExistence(timeout: 5))

    // Completing shows « Fait » with « Annuler », keeps the row a moment, then it leaves; Annuler brings it back.
    app.buttons["Terminer Appeler maman"].tap()
    XCTAssertTrue(element(app, "Fait : Appeler maman").waitForExistence(timeout: 2))
    XCTAssertTrue(app.buttons["Rouvrir Appeler maman"].exists, "lingers")
    screenshot("completed")
    sleep(3)
    XCTAssertFalse(app.buttons["Rouvrir Appeler maman"].exists, "left after a moment")
    app.buttons["Annuler"].tap()
    XCTAssertTrue(app.buttons["Terminer Appeler maman"].waitForExistence(timeout: 2))

    // Subtasks open from the counter.
    element(app, "1 sous-tâche").tap()
    XCTAssertTrue(element(app, "Faire la valise").waitForExistence(timeout: 2))

    // The menu shows completed reminders.
    app.buttons["Options de la liste"].tap()
    element(app, "Afficher les terminés").tap()
    XCTAssertTrue(element(app, "Lait").waitForExistence(timeout: 2))
    app.buttons["Options de la liste"].tap()
    element(app, "Masquer les terminés").tap()

    // Quick add understands French dates.
    element(app, "Nouveau rappel").tap()
    let field = app.textFields["Nouveau rappel"]
    XCTAssertTrue(field.waitForExistence(timeout: 2))
    field.typeText("Pain demain 9h")
    screenshot("quickadd")
    field.typeText("\n")
    XCTAssertTrue(element(app, "Pain").waitForExistence(timeout: 2))

    // Tapping a reminder edits it; Return goes on to a new one below; an empty new one goes away.
    element(app, "Arroser les plantes").tap()
    let title = app.textFields["Titre"]
    XCTAssertTrue(title.waitForExistence(timeout: 2))
    screenshot("editing")
    title.typeText(" vertes\n")
    XCTAssertTrue(app.textFields["Titre"].waitForExistence(timeout: 2))
    app.textFields["Titre"].typeText("Rempoter\n")
    XCTAssertTrue(element(app, "Rempoter").waitForExistence(timeout: 2) || app.textFields["Titre"].exists)
    app.textFields["Titre"].typeText("\n")
    sleep(1)
    screenshot("continued")
    XCTAssertTrue(element(app, "Arroser les plantes vertes").exists)
    XCTAssertTrue(element(app, "Rempoter").exists)

    // Swipe to delete, with « Annuler ».
    element(app, "Acheter du pain").swipeLeft()
    app.buttons["Supprimer"].tap()
    XCTAssertTrue(element(app, "Supprimé : Acheter du pain").waitForExistence(timeout: 2))
    app.buttons["Annuler"].tap()
    XCTAssertTrue(element(app, "Acheter du pain").waitForExistence(timeout: 2))

    // Long press and drag reorders.
    let from = element(app, "Préparer le voyage")
    let to = element(app, "Appeler maman")
    from.press(forDuration: 0.8, thenDragTo: to)
    XCTAssertTrue(element(app, "Déplacé : Préparer le voyage").waitForExistence(timeout: 3))
    screenshot("moved")
    XCTAssertLessThan(element(app, "Préparer le voyage").frame.minY, element(app, "Appeler maman").frame.minY)
  }

  func testLeavingAListEndsEditing() throws {
    let app = launchTickle(open: "none")
    XCTAssertTrue(app.staticTexts["Rappels"].waitForExistence(timeout: 5))
    app.staticTexts["Rappels"].tap()
    XCTAssertTrue(element(app, "Arroser les plantes").waitForExistence(timeout: 3))
    element(app, "Arroser les plantes").tap()
    XCTAssertTrue(app.textFields["Titre"].waitForExistence(timeout: 2))

    // Back to the lists, then into the same list again: the reminder isn't being edited any more.
    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Courses"].waitForExistence(timeout: 2))
    sleep(1)
    app.staticTexts["Rappels"].tap()
    XCTAssertTrue(element(app, "Appeler maman").waitForExistence(timeout: 3))
    sleep(1)
    screenshot("back-again")
    XCTAssertFalse(app.textFields["Titre"].exists, "still editing")
    XCTAssertTrue(element(app, "Arroser les plantes").exists)
  }

  /// A screen opened before Home was ever shown (a notification tapped while the app was closed): back on Home, its
  /// lists still open.
  func testHomeStillOpensListsAfterStartingOnAScreen() throws {
    let app = launchTickle(open: "today")
    XCTAssertTrue(element(app, "En retard").waitForExistence(timeout: 5))
    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Courses"].waitForExistence(timeout: 2))
    sleep(1)
    app.staticTexts["Rappels"].tap()
    XCTAssertTrue(element(app, "Appeler maman").waitForExistence(timeout: 3))
  }

  /// In Today, a new date or time moves a reminder to another group while it's edited: it stays the same row, with
  /// what was typed, and a new one not typed in yet isn't dropped on the way.
  func testEditingSurvivesMovingToAnotherGroup() throws {
    let app = launchTickle(open: "today")
    XCTAssertTrue(element(app, "!! Payer la facture").waitForExistence(timeout: 5))
    element(app, "!! Payer la facture").tap()
    let title = app.textFields["Titre"]
    XCTAssertTrue(title.waitForExistence(timeout: 2))
    title.typeText(" en ligne")
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Hier")).firstMatch.tap()
    app.buttons["Aujourd’hui"].firstMatch.tap()
    sleep(1)
    XCTAssertEqual(app.textFields["Titre"].value as? String, "Payer la facture d’électricité en ligne")

    // Return: a new reminder, due today. A time moves it from « Toute la journée » to « Soir ».
    app.textFields["Titre"].typeText("\n")
    sleep(1)
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Heure")).firstMatch.tap()
    app.buttons["18 h"].firstMatch.tap()
    sleep(1)
    screenshot("moved-while-editing")
    XCTAssertTrue(app.textFields["Titre"].exists, "still editing the new reminder")
    app.textFields["Titre"].typeText("Sortir le chien")
    XCTAssertEqual(app.textFields["Titre"].value as? String, "Sortir le chien")
  }

  @MainActor
  func testHomeToolbar() {
    let app = launchTickle(open: "none")
    let menu = app.navigationBars.buttons["Options des listes"]
    XCTAssertTrue(menu.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Listes"].exists)
    let add = app.toolbars.buttons["Nouveau rappel"]
    XCTAssertGreaterThan(add.frame.midX, app.frame.midX)

    menu.tap()
    app.buttons["Modifier"].tap()
    XCTAssertTrue(app.buttons["Modifier Rappels"].waitForExistence(timeout: 3))
    app.navigationBars.buttons["OK"].tap()

    menu.tap()
    app.buttons["Ajouter une liste"].tap()
    XCTAssertTrue(app.navigationBars["Nouvelle liste"].waitForExistence(timeout: 3))
    app.buttons["Annuler"].tap()

    menu.tap()
    app.buttons["Réglages et partage"].tap()
    XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 3))
  }

  /// « Ajouter et détailler… » opens the new reminder's details once the sheet is gone.
  func testAddAndDetail() throws {
    let app = launchTickle(open: "none")
    XCTAssertTrue(app.staticTexts["Rappels"].waitForExistence(timeout: 5))
    app.buttons["Nouveau rappel"].firstMatch.tap()
    sleep(1)
    app.typeText("Pain")
    app.buttons["Ajouter et détailler…"].tap()
    XCTAssertTrue(app.navigationBars["Détails"].waitForExistence(timeout: 3))
    XCTAssertEqual(app.textFields["Titre"].value as? String, "Pain")
  }

  func testSectionsAndMoveAcross() throws {
    let app = launchTickle(open: "list:courses")
    XCTAssertTrue(element(app, "Pâtes").waitForExistence(timeout: 5))
    element(app, "Pâtes").press(forDuration: 0.8, thenDragTo: element(app, "Yaourts"))
    screenshot("across-after")
    XCTAssertTrue(element(app, "Déplacé : Pâtes").waitForExistence(timeout: 3))
    screenshot("across")
    // Now above Yaourts, in « Frais ».
    XCTAssertLessThan(element(app, "Pâtes").frame.minY, element(app, "Yaourts").frame.minY)
    XCTAssertLessThan(app.textFields["Nom de la section"].firstMatch.frame.minY, element(app, "Pâtes").frame.minY)

    app.buttons["Options de la liste"].tap()
    app.buttons["Ajouter une section"].tap()
    sleep(1)
    app.typeText("Boissons\n")
    XCTAssertTrue(app.textFields.matching(identifier: "Nom de la section").allElementsBoundByIndex.contains { ($0.value as? String) == "Boissons" })
  }

  func testTodayGroups() throws {
    let app = launchTickle(open: "today")
    XCTAssertTrue(element(app, "En retard").waitForExistence(timeout: 5))
    // Today's new reminders are due today.
    element(app, "Nouveau rappel").tap()
    app.textFields["Nouveau rappel"].typeText("Sortir le chien\n")
    XCTAssertTrue(element(app, "Sortir le chien").waitForExistence(timeout: 2))
    XCTAssertTrue(element(app, "Toute la journée").exists)
  }
}
