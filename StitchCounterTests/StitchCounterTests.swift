//
//  StitchCounterTests.swift
//  StitchCounterTests
//
//  Created by Marcia Orezzoli on 23/06/2026.
//

import XCTest
@testable import StitchCounter

final class StitchCounterTests: XCTestCase {
    private var suiteName: String!
    private var userDefaults: UserDefaults!

    override func setUpWithError() throws {
        suiteName = "ProjectStoreTests-\(UUID().uuidString)"
        userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        suiteName = nil
    }

    /// Los tests no hablan con el reloj: `syncService: nil` deja el store puro.
    private func makeStore() -> ProjectStore {
        ProjectStore(userDefaults: userDefaults, syncService: nil)
    }

    // MARK: - Persistencia

    func testProjectStorePersistsEachProjectCounter() throws {
        let store = makeStore()

        let sweater = store.addProject(name: "Sweater")
        let scarf = store.addProject(name: "Bufanda")

        store.updateCounts(for: sweater.id, stitchCount: 24, rowCount: 8)
        store.updateCounts(for: scarf.id, stitchCount: 12, rowCount: 3)

        let reloadedStore = makeStore()

        XCTAssertEqual(reloadedStore.projects.count, 2)
        XCTAssertEqual(reloadedStore.project(id: sweater.id)?.name, "Sweater")
        XCTAssertEqual(reloadedStore.project(id: sweater.id)?.stitchCount, 24)
        XCTAssertEqual(reloadedStore.project(id: sweater.id)?.rowCount, 8)
        XCTAssertEqual(reloadedStore.project(id: sweater.id)?.displayStitchCounterName, "Puntos")
        XCTAssertEqual(reloadedStore.project(id: sweater.id)?.displayRowCounterName, "Vueltas")
        XCTAssertEqual(reloadedStore.project(id: scarf.id)?.name, "Bufanda")
        XCTAssertEqual(reloadedStore.project(id: scarf.id)?.stitchCount, 12)
        XCTAssertEqual(reloadedStore.project(id: scarf.id)?.rowCount, 3)
    }

    func testProjectStoreDoesNotAllowNegativeCounters() throws {
        let store = makeStore()
        let project = store.addProject()

        store.adjustRowCount(for: project.id, by: -1)
        store.adjustStitchCount(for: project.id, by: -1)

        XCTAssertEqual(store.project(id: project.id)?.rowCount, 0)
        XCTAssertEqual(store.project(id: project.id)?.stitchCount, 0)
    }

    func testProjectStoreMigratesLegacyCounterValues() throws {
        userDefaults.set(7, forKey: "rowCount")
        userDefaults.set(31, forKey: "stitchCount")

        let store = makeStore()

        XCTAssertEqual(store.projects.count, 1)
        XCTAssertEqual(store.projects.first?.name, "Mi proyecto")
        XCTAssertEqual(store.projects.first?.rowCount, 7)
        XCTAssertEqual(store.projects.first?.stitchCount, 31)
    }

    func testProjectStorePersistsCounterNames() throws {
        let store = makeStore()
        let project = store.addProject()

        store.updateRowCounterName(for: project.id, name: "Rondas")
        store.updateStitchCounterName(for: project.id, name: "Aumentos")

        let reloadedStore = makeStore()

        XCTAssertEqual(reloadedStore.project(id: project.id)?.displayRowCounterName, "Rondas")
        XCTAssertEqual(reloadedStore.project(id: project.id)?.displayStitchCounterName, "Aumentos")
    }

    func testProjectDecodesStoredProjectsWithoutCounterNames() throws {
        let id = UUID()
        let legacyJSON = """
        [
          {
            "id": "\(id.uuidString)",
            "name": "Proyecto viejo",
            "stitchCount": 9,
            "rowCount": 4
          }
        ]
        """

        userDefaults.set(Data(legacyJSON.utf8), forKey: "stitchProjects")

        let store = makeStore()

        XCTAssertEqual(store.project(id: id)?.displayRowCounterName, "Vueltas")
        XCTAssertEqual(store.project(id: id)?.displayStitchCounterName, "Puntos")
    }

    func testProjectWithoutStoredDateIsTreatedAsOldest() throws {
        let id = UUID()
        let legacyJSON = """
        [{"id":"\(id.uuidString)","name":"Viejo","stitchCount":1,"rowCount":1}]
        """
        userDefaults.set(Data(legacyJSON.utf8), forKey: "stitchProjects")

        let store = makeStore()

        XCTAssertEqual(store.project(id: id)?.updatedAt, .distantPast)
    }

    // MARK: - Fusión entre reloj y teléfono

    func testMergeKeepsMostRecentEditOfTheSameProject() throws {
        let id = UUID()
        let older = StitchProject(
            id: id, name: "Bufanda", stitchCount: 5, rowCount: 1,
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let newer = StitchProject(
            id: id, name: "Bufanda", stitchCount: 40, rowCount: 9,
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [older]),
            remote: ProjectSnapshot(projects: [newer])
        )

        XCTAssertEqual(merged.projects.count, 1)
        XCTAssertEqual(merged.projects.first?.stitchCount, 40)
        XCTAssertEqual(merged.projects.first?.rowCount, 9)
    }

    func testMergeIsSymmetricRegardlessOfWhichSideIsLocal() throws {
        let id = UUID()
        let older = StitchProject(id: id, name: "A", stitchCount: 5, updatedAt: Date(timeIntervalSince1970: 1_000))
        let newer = StitchProject(id: id, name: "A", stitchCount: 40, updatedAt: Date(timeIntervalSince1970: 2_000))

        let oneWay = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [older]),
            remote: ProjectSnapshot(projects: [newer])
        )
        let otherWay = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [newer]),
            remote: ProjectSnapshot(projects: [older])
        )

        XCTAssertEqual(oneWay.projects, otherWay.projects)
    }

    func testMergeKeepsProjectsThatOnlyExistOnOneSide() throws {
        let mine = StitchProject(name: "Solo en el teléfono")
        let theirs = StitchProject(name: "Solo en el reloj")

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [mine]),
            remote: ProjectSnapshot(projects: [theirs])
        )

        XCTAssertEqual(merged.projects.count, 2)
        XCTAssertEqual(merged.projects.first?.id, mine.id, "el orden local se preserva")
        XCTAssertEqual(merged.projects.last?.id, theirs.id)
    }

    func testDeletedProjectIsNotResurrectedByTheOtherDevice() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let project = StitchProject(
            name: "Borrado",
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let tombstone = ProjectTombstone(id: project.id, deletedAt: Date(timeIntervalSince1970: 2_000))

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [], tombstones: [tombstone]),
            remote: ProjectSnapshot(projects: [project]),
            now: now
        )

        XCTAssertTrue(merged.projects.isEmpty)
        XCTAssertEqual(merged.tombstones.count, 1, "la lápida se conserva hasta que caduque")
    }

    func testEditAfterDeletionRevivesTheProject() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let project = StitchProject(
            name: "Seguí tejiendo",
            stitchCount: 12,
            updatedAt: Date(timeIntervalSince1970: 3_000)
        )
        let tombstone = ProjectTombstone(id: project.id, deletedAt: Date(timeIntervalSince1970: 2_000))

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [], tombstones: [tombstone]),
            remote: ProjectSnapshot(projects: [project]),
            now: now
        )

        XCTAssertEqual(merged.projects.count, 1)
        XCTAssertEqual(merged.projects.first?.stitchCount, 12)
        XCTAssertTrue(merged.tombstones.isEmpty, "la lápida se descarta al revivir")
    }

    func testOldTombstonesArePruned() throws {
        let now = Date(timeIntervalSince1970: 10_000_000)
        let stale = ProjectTombstone(
            id: UUID(),
            deletedAt: now.addingTimeInterval(-ProjectMerge.tombstoneLifetime - 1)
        )
        let fresh = ProjectTombstone(id: UUID(), deletedAt: now.addingTimeInterval(-60))

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(tombstones: [stale, fresh]),
            remote: .empty,
            now: now
        )

        XCTAssertEqual(merged.tombstones.map(\.id), [fresh.id])
    }

    func testStoreAppliesRemoteSnapshot() throws {
        let store = makeStore()
        let mine = store.addProject(name: "Teléfono")
        let theirs = StitchProject(name: "Reloj", stitchCount: 7)

        store.apply(ProjectSnapshot(projects: [theirs]))

        XCTAssertEqual(store.projects.count, 2)
        XCTAssertEqual(store.project(id: theirs.id)?.stitchCount, 7)
        XCTAssertEqual(store.projects.first?.id, mine.id)

        let reloadedStore = makeStore()
        XCTAssertEqual(reloadedStore.projects.count, 2, "lo fusionado también se guarda")
    }

    // MARK: - Deshacer

    func testUndoRestoresPreviousCount() throws {
        let store = makeStore()
        let project = store.addProject(name: "Bufanda")
        store.updateRowCount(for: project.id, rowCount: 10)
        store.adjustRowCount(for: project.id, by: 1)

        XCTAssertEqual(store.project(id: project.id)?.rowCount, 11)

        store.undo()

        XCTAssertEqual(store.project(id: project.id)?.rowCount, 10)
    }

    func testUndoIsUnavailableWithNothingToUndo() throws {
        let store = makeStore()
        XCTAssertFalse(store.canUndo)

        store.addProject()
        XCTAssertTrue(store.canUndo)
    }

    func testUndoStampsRestoredValuesAsANewEdit() throws {
        let store = makeStore()
        let project = store.addProject(name: "Bufanda")
        store.updateRowCount(for: project.id, rowCount: 10)
        let beforeUndo = try XCTUnwrap(store.project(id: project.id)).updatedAt

        store.adjustRowCount(for: project.id, by: 1)
        store.undo()

        let restored = try XCTUnwrap(store.project(id: project.id))
        XCTAssertEqual(restored.rowCount, 10)
        XCTAssertGreaterThan(
            restored.updatedAt, beforeUndo,
            "sin sellar la hora, el reloj tendría una versión más nueva y desharía el deshacer"
        )
    }

    func testUndoOfADeleteBringsTheProjectBackAndDropsItsTombstone() throws {
        let store = makeStore()
        let project = store.addProject(name: "Sin querer")
        store.deleteProject(id: project.id)
        XCTAssertTrue(store.projects.isEmpty)

        store.undo()

        XCTAssertEqual(store.projects.count, 1)

        // La lápida tiene que haberse ido: si no, la fusión lo volvería a borrar.
        store.apply(ProjectSnapshot(projects: store.projects))
        XCTAssertEqual(store.projects.count, 1, "no debe volver a borrarse al sincronizar")
    }

    func testRemoteChangeClearsUndoToAvoidDiscardingIt() throws {
        let store = makeStore()
        let project = store.addProject(name: "Local")
        store.adjustRowCount(for: project.id, by: 1)
        XCTAssertTrue(store.canUndo)

        store.apply(ProjectSnapshot(projects: [StitchProject(name: "Del reloj")]))

        XCTAssertFalse(store.canUndo, "deshacer borraría el proyecto que acaba de llegar")
    }

    func testStoreRecordsTombstoneOnDeleteSoItSurvivesSync() throws {
        let store = makeStore()
        let project = store.addProject(name: "Para borrar")
        store.deleteProject(id: project.id)

        XCTAssertTrue(store.projects.isEmpty)

        // El otro dispositivo todavía lo tiene y lo manda de vuelta.
        store.apply(ProjectSnapshot(projects: [project]))

        XCTAssertTrue(store.projects.isEmpty, "no debe resucitar")
    }

    // MARK: - Vista completa

    func testOldProjectsOpenInTheSimpleViewWithNothingExtra() throws {
        let id = UUID()
        let legacyJSON = """
        [{"id":"\(id.uuidString)","name":"Viejo","stitchCount":1,"rowCount":1}]
        """
        userDefaults.set(Data(legacyJSON.utf8), forKey: "stitchProjects")

        let project = try XCTUnwrap(makeStore().project(id: id))

        XCTAssertEqual(project.viewMode, .simple)
        XCTAssertEqual(project.status, .inProgress)
        XCTAssertFalse(project.isFavorite)
        XCTAssertNil(project.rowGoal)
        XCTAssertEqual(project.notes, "")
        XCTAssertNil(project.stitchGoal)
        XCTAssertTrue(project.extraCounters.isEmpty)
        XCTAssertEqual(project.blocks, [.counter(.rows), .counter(.stitches)])
    }

    func testUnknownStatusFallsBackInsteadOfLosingTheLibrary() throws {
        let id = UUID()
        let futureJSON = """
        [{"id":"\(id.uuidString)","name":"Del futuro","stitchCount":1,"rowCount":1,
          "status":"paused","viewMode":"giant"}]
        """
        userDefaults.set(Data(futureJSON.utf8), forKey: "stitchProjects")

        let project = try XCTUnwrap(makeStore().project(id: id))

        XCTAssertEqual(project.status, .inProgress)
        XCTAssertEqual(project.viewMode, .simple)
    }

    func testCompleteViewFieldsPersist() throws {
        let store = makeStore()
        let project = store.addProject(name: "Suéter")

        store.updateViewMode(for: project.id, viewMode: .complete)
        store.updateRowGoal(for: project.id, rowGoal: 120)
        store.updateStatus(for: project.id, status: .finished)
        store.updateNotes(for: project.id, notes: "Merino, aguja 4 mm")
        store.toggleFavorite(for: project.id)

        let reloaded = try XCTUnwrap(makeStore().project(id: project.id))

        XCTAssertEqual(reloaded.viewMode, .complete)
        XCTAssertEqual(reloaded.rowGoal, 120)
        XCTAssertEqual(reloaded.status, .finished)
        XCTAssertEqual(reloaded.notes, "Merino, aguja 4 mm")
        XCTAssertTrue(reloaded.isFavorite)
    }

    func testGoingBackToSimpleKeepsTheCompleteViewData() throws {
        let store = makeStore()
        let project = store.addProject()
        store.updateViewMode(for: project.id, viewMode: .complete)
        store.updateRowGoal(for: project.id, rowGoal: 50)

        store.updateViewMode(for: project.id, viewMode: .simple)

        XCTAssertEqual(store.project(id: project.id)?.rowGoal, 50)
    }

    func testRowGoalOfZeroMeansNoGoal() throws {
        let store = makeStore()
        let project = store.addProject()

        store.updateRowGoal(for: project.id, rowGoal: 0)

        XCTAssertNil(store.project(id: project.id)?.rowGoal)
        XCTAssertNil(store.project(id: project.id)?.rowProgress)
    }

    func testRowProgressStopsAtTheGoal() throws {
        var project = StitchProject(name: "A", rowCount: 30, rowGoal: 120)
        XCTAssertEqual(try XCTUnwrap(project.rowProgress), 0.25, accuracy: 0.0001)

        project.rowCount = 150
        XCTAssertEqual(project.rowProgress, 1)
    }

    func testSwitchingViewIsNotUndoneByTheUndoButton() throws {
        let store = makeStore()
        let project = store.addProject()
        store.adjustRowCount(for: project.id, by: 1)

        store.updateViewMode(for: project.id, viewMode: .complete)
        store.undo()

        let restored = try XCTUnwrap(store.project(id: project.id))
        XCTAssertEqual(restored.rowCount, 0, "deshacer apunta al último toque del contador")
        XCTAssertEqual(restored.viewMode, .complete, "y no te saca de la vista que elegiste")
    }

    func testNewFieldsCountAsContentForSync() throws {
        let original = StitchProject(name: "A")
        var favorite = original
        favorite.isFavorite = true
        var restamped = original
        restamped.updatedAt = Date(timeIntervalSince1970: 0)

        XCTAssertFalse(original.hasSameContent(as: favorite))
        XCTAssertTrue(original.hasSameContent(as: restamped), "la fecha no es contenido")
    }

    // MARK: - Objetivo por contador

    func testProgressShowsWhatIsLeftAndThePercent() throws {
        var project = StitchProject(name: "A", rowCount: 30, rowGoal: 120)
        let progress = try XCTUnwrap(project.progress(of: .rows))
        XCTAssertEqual(progress.remaining, 90)
        XCTAssertEqual(progress.percent, 25)
        XCTAssertFalse(progress.isDone)

        project.rowCount = 150
        let done = try XCTUnwrap(project.progress(of: .rows))
        XCTAssertEqual(done.remaining, 0, "pasarse del objetivo no da negativo")
        XCTAssertEqual(done.percent, 100)
        XCTAssertTrue(done.isDone)

        project.rowGoal = nil
        XCTAssertNil(project.progress(of: .rows))
    }

    func testPercentDoesNotShowHundredBeforeTheGoal() throws {
        let project = StitchProject(name: "A", rowCount: 199, rowGoal: 200)
        XCTAssertEqual(project.progress(of: .rows)?.percent, 99)
        XCTAssertEqual(project.progress(of: .rows)?.remaining, 1)
    }

    func testEveryCounterCanHaveItsOwnGoal() throws {
        let store = makeStore()
        let project = store.addProject()
        let extra = try XCTUnwrap(store.addExtraCounter(for: project.id))

        store.updateGoal(for: project.id, counter: .rows, goal: 7)
        store.updateGoal(for: project.id, counter: .stitches, goal: 8)
        store.updateGoal(for: project.id, counter: .extra(extra.id), goal: 3)
        store.adjustCount(for: project.id, counter: .stitches, by: 2)

        let reloaded = try XCTUnwrap(makeStore().project(id: project.id))
        XCTAssertEqual(reloaded.rowGoal, 7)
        XCTAssertEqual(reloaded.stitchGoal, 8)
        XCTAssertEqual(reloaded.extraCounters.first?.goal, 3)
        XCTAssertEqual(reloaded.progress(of: .stitches)?.remaining, 6)
    }

    func testGoalOfZeroRemovesItsProgress() throws {
        let store = makeStore()
        let project = store.addProject()
        store.updateGoal(for: project.id, counter: .stitches, goal: 8)

        store.updateGoal(for: project.id, counter: .stitches, goal: 0)

        let updated = try XCTUnwrap(store.project(id: project.id))
        XCTAssertNil(updated.stitchGoal)
        XCTAssertFalse(updated.blocks.contains(.progress(.stitches)))
    }

    // MARK: - Orden de la pantalla

    func testNewGoalShowsItsProgressRightBelowItsCounter() throws {
        let project = StitchProject(name: "A", rowGoal: 7, stitchGoal: 8)

        XCTAssertEqual(project.blocks, [
            .counter(.rows), .progress(.rows),
            .counter(.stitches), .progress(.stitches)
        ])
    }

    func testProgressCanBeDraggedBetweenCounters() throws {
        let store = makeStore()
        let project = store.addProject()
        store.updateGoal(for: project.id, counter: .stitches, goal: 8)

        // Arriba de todo…
        store.moveBlock(for: project.id, block: .progress(.stitches), to: .counter(.rows))
        XCTAssertEqual(store.project(id: project.id)?.blocks, [
            .progress(.stitches), .counter(.rows), .counter(.stitches)
        ])

        // …y de vuelta al medio.
        store.moveBlock(for: project.id, block: .progress(.stitches), to: .counter(.rows))
        XCTAssertEqual(makeStore().project(id: project.id)?.blocks, [
            .counter(.rows), .progress(.stitches), .counter(.stitches)
        ])
    }

    func testCountersCanBeReordered() throws {
        let store = makeStore()
        let project = store.addProject()

        store.moveBlock(for: project.id, block: .counter(.stitches), to: .counter(.rows))

        XCTAssertEqual(store.project(id: project.id)?.blocks, [
            .counter(.stitches), .counter(.rows)
        ])
    }

    func testReorderingIsNotUndone() throws {
        let store = makeStore()
        let project = store.addProject()
        store.adjustRowCount(for: project.id, by: 1)

        store.moveBlock(for: project.id, block: .counter(.stitches), to: .counter(.rows))
        store.undo()

        let restored = try XCTUnwrap(store.project(id: project.id))
        XCTAssertEqual(restored.rowCount, 0, "deshacer apunta al último toque")
        XCTAssertEqual(restored.blocks.first, .counter(.stitches), "y no desarma el orden")
    }

    func testSavedOrderDropsWhatNoLongerExistsAndAddsWhatIsNew() throws {
        let gone = UUID()
        var project = StitchProject(
            name: "A",
            stitchGoal: 8,
            layout: [
                .counter(.stitches),
                .counter(.extra(gone)),
                .progress(.rows),
                .counter(.rows)
            ]
        )
        let extra = ExtraCounter(name: "Aumentos")
        project.extraCounters = [extra]

        XCTAssertEqual(project.blocks, [
            .counter(.stitches), .progress(.stitches),
            .counter(.rows),
            .counter(.extra(extra.id))
        ])
    }

    func testFirstProgressFollowsTheScreenOrder() throws {
        var project = StitchProject(name: "A", stitchCount: 2, rowCount: 1, rowGoal: 7, stitchGoal: 8)
        XCTAssertEqual(project.firstProgress?.goal, 7)

        project.moveBlock(.progress(.stitches), to: .counter(.rows))
        XCTAssertEqual(project.firstProgress?.goal, 8)
    }

    func testUnknownLayoutFallsBackToTheUsualOrder() throws {
        let id = UUID()
        let futureJSON = """
        [{"id":"\(id.uuidString)","name":"Del futuro","stitchCount":1,"rowCount":1,
          "layout":[{"sideways":{}}]}]
        """
        userDefaults.set(Data(futureJSON.utf8), forKey: "stitchProjects")

        XCTAssertEqual(makeStore().project(id: id)?.blocks, [.counter(.rows), .counter(.stitches)])
    }

    // MARK: - Contadores extra

    func testExtraCountersCountAndPersist() throws {
        let store = makeStore()
        let project = store.addProject()
        let counter = try XCTUnwrap(store.addExtraCounter(for: project.id))

        store.adjustExtraCounter(for: project.id, counterID: counter.id, by: 1)
        store.adjustExtraCounter(for: project.id, counterID: counter.id, by: 1)
        store.updateExtraCounterName(for: project.id, counterID: counter.id, name: "Aumentos")

        let reloaded = try XCTUnwrap(makeStore().project(id: project.id))
        XCTAssertEqual(reloaded.extraCounters.count, 1)
        XCTAssertEqual(reloaded.extraCounters.first?.name, "Aumentos")
        XCTAssertEqual(reloaded.extraCounters.first?.count, 2)
        XCTAssertEqual(reloaded.rowCount, 0, "los extra no tocan las vueltas")
        XCTAssertEqual(reloaded.stitchCount, 0, "ni los puntos")
    }

    func testExtraCounterDoesNotGoNegative() throws {
        let store = makeStore()
        let project = store.addProject()
        let counter = try XCTUnwrap(store.addExtraCounter(for: project.id))

        store.adjustExtraCounter(for: project.id, counterID: counter.id, by: -1)

        XCTAssertEqual(store.project(id: project.id)?.extraCounters.first?.count, 0)
    }

    func testNewExtraCountersGetNumberedNames() throws {
        let store = makeStore()
        let project = store.addProject()

        store.addExtraCounter(for: project.id)
        store.addExtraCounter(for: project.id)

        let names = store.project(id: project.id)?.extraCounters.map(\.name)
        XCTAssertEqual(names, ["Contador 1", "Contador 2"])
    }

    func testExtraCountersStopAtTheLimit() throws {
        let store = makeStore()
        let project = store.addProject()

        for _ in 0..<StitchProject.maxExtraCounters {
            XCTAssertNotNil(store.addExtraCounter(for: project.id))
        }

        XCTAssertNil(store.addExtraCounter(for: project.id))
        XCTAssertEqual(
            store.project(id: project.id)?.extraCounters.count,
            StitchProject.maxExtraCounters
        )
        XCTAssertEqual(store.project(id: project.id)?.canAddExtraCounter, false)
    }

    func testRemovingAnExtraCounterCanBeUndone() throws {
        let store = makeStore()
        let project = store.addProject()
        let counter = try XCTUnwrap(store.addExtraCounter(for: project.id))
        store.adjustExtraCounter(for: project.id, counterID: counter.id, by: 5)

        store.removeExtraCounter(for: project.id, counterID: counter.id)
        XCTAssertEqual(store.project(id: project.id)?.extraCounters.isEmpty, true)

        store.undo()
        XCTAssertEqual(store.project(id: project.id)?.extraCounters.first?.count, 5)
    }

    func testExtraCountersCountAsContentForSync() throws {
        let original = StitchProject(name: "A")
        var withCounter = original
        withCounter.extraCounters = [ExtraCounter(name: "Aumentos", count: 3)]

        XCTAssertFalse(original.hasSameContent(as: withCounter))

        let merged = ProjectMerge.merge(
            local: ProjectSnapshot(projects: [original]),
            remote: ProjectSnapshot(projects: [{
                var newer = withCounter
                newer.updatedAt = original.updatedAt.addingTimeInterval(1)
                return newer
            }()])
        )
        XCTAssertEqual(merged.projects.first?.extraCounters.first?.count, 3)
    }
}
