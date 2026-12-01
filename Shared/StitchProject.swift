import Foundation

/// Un contador que se suma a Vueltas y Puntos, para lo que el proyecto pida:
/// aumentos, repeticiones del patrón, cambios de color…
struct ExtraCounter: Identifiable, Codable, Equatable {
    static let defaultName = "Contador"

    let id: UUID
    var name: String
    var count: Int
    /// A cuánto se quiere llegar. `nil` es sin objetivo.
    var goal: Int?

    init(
        id: UUID = UUID(),
        name: String = ExtraCounter.defaultName,
        count: Int = 0,
        goal: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.count = count
        self.goal = goal
    }

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? ExtraCounter.defaultName : trimmedName
    }
}

/// Cuál de los contadores de un proyecto.
enum CounterID: Hashable, Codable {
    case rows
    case stitches
    case extra(UUID)
}

/// Cada pieza de la pantalla de un proyecto: un contador o la barrita de
/// progreso de un contador. Se guardan en el orden en que se acomodaron.
enum ProjectBlock: Hashable, Codable {
    case counter(CounterID)
    case progress(CounterID)

    var counterID: CounterID {
        switch self {
        case .counter(let id), .progress(let id):
            return id
        }
    }
}

/// Cuánto le falta a un contador para llegar a su objetivo.
struct CounterProgress: Equatable {
    let value: Int
    let goal: Int

    var remaining: Int { max(0, goal - value) }
    var isDone: Bool { value >= goal }

    /// Entre 0 y 1.
    var fraction: Double { min(1, Double(value) / Double(goal)) }

    /// Redondeado para abajo: no dice 100 % mientras falte algo.
    var percent: Int { Int((fraction * 100).rounded(.down)) }
}

struct StitchProject: Identifiable, Codable, Equatable {
    static let defaultRowCounterName = "Vueltas"
    static let defaultStitchCounterName = "Puntos"

    /// Tope de contadores extra. Más que esto no entra cómodo en pantalla, y
    /// en el reloj serían demasiadas páginas para pasar.
    static let maxExtraCounters = 6

    /// En qué etapa está el proyecto. Sirve para filtrar la lista.
    enum Status: String, Codable, CaseIterable, Identifiable {
        case inProgress
        case finished
        case archived

        var id: String { rawValue }

        var label: String {
            switch self {
            case .inProgress:
                return "En progreso"
            case .finished:
                return "Finalizado"
            case .archived:
                return "Archivado"
            }
        }
    }

    /// Cómo se ve el proyecto en el teléfono. La simple son solo los dos
    /// contadores; la completa suma objetivo, estado y notas. Es como la
    /// calculadora: se elige por proyecto y lo que se carga en la completa no
    /// se pierde al volver a la simple, solo se oculta.
    enum ViewMode: String, Codable, CaseIterable, Identifiable {
        case simple
        case complete

        var id: String { rawValue }

        var label: String {
            switch self {
            case .simple:
                return "Simple"
            case .complete:
                return "Completa"
            }
        }
    }

    let id: UUID
    var name: String
    var stitchCount: Int
    var rowCount: Int
    var stitchCounterName: String
    var rowCounterName: String
    var notes: String
    /// Objetivo de cada uno de los dos contadores fijos. `nil` es sin objetivo.
    var rowGoal: Int?
    var stitchGoal: Int?
    var status: Status
    var isFavorite: Bool
    var viewMode: ViewMode
    var extraCounters: [ExtraCounter]
    /// El orden de la pantalla tal como se guardó. Puede traer piezas que ya
    /// no existen o faltarle nuevas: lo que se muestra es `blocks`.
    var layout: [ProjectBlock]

    /// Momento de la última edición. Es lo que decide quién gana cuando el
    /// reloj y el teléfono editaron el mismo proyecto sin verse.
    var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case stitchCount
        case rowCount
        case stitchCounterName
        case rowCounterName
        case notes
        case rowGoal
        case stitchGoal
        case status
        case isFavorite
        case viewMode
        case extraCounters
        case layout
        case updatedAt
    }

    init(
        id: UUID = UUID(),
        name: String,
        stitchCount: Int = 0,
        rowCount: Int = 0,
        stitchCounterName: String = StitchProject.defaultStitchCounterName,
        rowCounterName: String = StitchProject.defaultRowCounterName,
        notes: String = "",
        rowGoal: Int? = nil,
        stitchGoal: Int? = nil,
        status: Status = .inProgress,
        isFavorite: Bool = false,
        viewMode: ViewMode = .simple,
        extraCounters: [ExtraCounter] = [],
        layout: [ProjectBlock] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.stitchCount = stitchCount
        self.rowCount = rowCount
        self.stitchCounterName = stitchCounterName
        self.rowCounterName = rowCounterName
        self.notes = notes
        self.rowGoal = rowGoal
        self.stitchGoal = stitchGoal
        self.status = status
        self.isFavorite = isFavorite
        self.viewMode = viewMode
        self.extraCounters = extraCounters
        self.layout = layout
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        stitchCount = try container.decode(Int.self, forKey: .stitchCount)
        rowCount = try container.decode(Int.self, forKey: .rowCount)
        stitchCounterName = try container.decodeIfPresent(
            String.self,
            forKey: .stitchCounterName
        ) ?? StitchProject.defaultStitchCounterName
        rowCounterName = try container.decodeIfPresent(
            String.self,
            forKey: .rowCounterName
        ) ?? StitchProject.defaultRowCounterName

        // Los proyectos guardados antes de la vista completa no traen estos
        // campos: arrancan como un proyecto simple, en progreso y sin nada más.
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        rowGoal = try container.decodeIfPresent(Int.self, forKey: .rowGoal)
            .flatMap { $0 > 0 ? $0 : nil }
        stitchGoal = try container.decodeIfPresent(Int.self, forKey: .stitchGoal)
            .flatMap { $0 > 0 ? $0 : nil }
        // Un valor desconocido (de una versión futura) cae al default en vez
        // de hacer fallar la lectura de toda la biblioteca.
        status = (try? container.decodeIfPresent(Status.self, forKey: .status)) ?? .inProgress
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        viewMode = (try? container.decodeIfPresent(ViewMode.self, forKey: .viewMode)) ?? .simple

        // Los proyectos anteriores no tienen contadores extra ni un orden
        // guardado: se ven en el orden de siempre.
        extraCounters = (try? container.decodeIfPresent(
            [ExtraCounter].self,
            forKey: .extraCounters
        )) ?? []
        layout = (try? container.decodeIfPresent(
            [ProjectBlock].self,
            forKey: .layout
        )) ?? []

        // Los proyectos guardados antes de la sincronización no tienen fecha.
        // Se tratan como los más viejos posibles: la primera edición real,
        // venga de donde venga, los pisa.
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
            ?? .distantPast
    }

    /// Compara lo que el usuario ve, ignorando la fecha de edición. Sirve para
    /// saber si dos versiones del mismo proyecto difieren de verdad.
    func hasSameContent(as other: StitchProject) -> Bool {
        var stamped = other
        stamped.updatedAt = updatedAt
        return self == stamped
    }

    /// Qué parte del objetivo de vueltas va hecha, entre 0 y 1. `nil` si el
    /// proyecto no tiene objetivo.
    var rowProgress: Double? {
        guard let rowGoal, rowGoal > 0 else { return nil }
        return min(1, Double(rowCount) / Double(rowGoal))
    }

    // MARK: - Contadores

    /// Todos los contadores, en el orden en que se crearon.
    var counterIDs: [CounterID] {
        [.rows, .stitches] + extraCounters.map { .extra($0.id) }
    }

    func count(of counter: CounterID) -> Int? {
        switch counter {
        case .rows:
            return rowCount
        case .stitches:
            return stitchCount
        case .extra(let id):
            return extraCounters.first { $0.id == id }?.count
        }
    }

    func goal(of counter: CounterID) -> Int? {
        switch counter {
        case .rows:
            return rowGoal
        case .stitches:
            return stitchGoal
        case .extra(let id):
            return extraCounters.first { $0.id == id }?.goal
        }
    }

    func progress(of counter: CounterID) -> CounterProgress? {
        guard let target = goal(of: counter), target > 0,
              let value = count(of: counter) else {
            return nil
        }
        return CounterProgress(value: value, goal: target)
    }

    func displayName(of counter: CounterID) -> String {
        switch counter {
        case .rows:
            return displayRowCounterName
        case .stitches:
            return displayStitchCounterName
        case .extra(let id):
            return extraCounters.first { $0.id == id }?.displayName ?? ExtraCounter.defaultName
        }
    }

    /// Cero o menos queda sin objetivo. Un contador que no existe no cambia.
    mutating func setGoal(_ newGoal: Int?, for counter: CounterID) {
        let validGoal = newGoal.flatMap { $0 > 0 ? $0 : nil }
        switch counter {
        case .rows:
            rowGoal = validGoal
        case .stitches:
            stitchGoal = validGoal
        case .extra(let id):
            guard let index = extraCounters.firstIndex(where: { $0.id == id }) else { return }
            extraCounters[index].goal = validGoal
        }
    }

    /// Nunca menos de cero.
    mutating func setCount(_ newCount: Int, for counter: CounterID) {
        let validCount = max(0, newCount)
        switch counter {
        case .rows:
            rowCount = validCount
        case .stitches:
            stitchCount = validCount
        case .extra(let id):
            guard let index = extraCounters.firstIndex(where: { $0.id == id }) else { return }
            extraCounters[index].count = validCount
        }
    }

    // MARK: - Orden de la pantalla

    /// Lo que se ve, en orden. Parte de lo guardado, descarta lo que ya no
    /// existe (un contador quitado, el progreso de uno sin objetivo) y suma lo
    /// nuevo: un contador nuevo va al final y el progreso de un objetivo nuevo
    /// va justo debajo de su contador.
    var blocks: [ProjectBlock] {
        let counters = counterIDs
        let available = Set(counters)

        var result: [ProjectBlock] = []
        var placed = Set<ProjectBlock>()

        for block in layout where !placed.contains(block) {
            let counter = block.counterID
            guard available.contains(counter) else { continue }
            if case .progress = block, progress(of: counter) == nil { continue }
            result.append(block)
            placed.insert(block)
        }

        for counter in counters where !placed.contains(.counter(counter)) {
            result.append(.counter(counter))
            placed.insert(.counter(counter))
        }

        for counter in counters where progress(of: counter) != nil {
            let block = ProjectBlock.progress(counter)
            guard !placed.contains(block),
                  let index = result.firstIndex(of: .counter(counter)) else { continue }
            result.insert(block, at: index + 1)
            placed.insert(block)
        }

        return result
    }

    /// Lleva `block` al lugar que ocupa `target`. Bajando queda después de
    /// `target` y subiendo antes, que es lo que se espera al arrastrar.
    mutating func moveBlock(_ block: ProjectBlock, to target: ProjectBlock) {
        var current = blocks
        guard block != target,
              let from = current.firstIndex(of: block),
              let to = current.firstIndex(of: target) else { return }
        current.remove(at: from)
        current.insert(block, at: to)
        layout = current
    }

    /// El primer progreso de la pantalla, para la lista de proyectos.
    var firstProgress: CounterProgress? {
        for case .progress(let counter) in blocks {
            if let progress = progress(of: counter) {
                return progress
            }
        }
        return nil
    }

    var canAddExtraCounter: Bool {
        extraCounters.count < StitchProject.maxExtraCounters
    }

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? "Proyecto sin nombre" : trimmedName
    }

    var displayStitchCounterName: String {
        displayCounterName(
            stitchCounterName,
            defaultName: StitchProject.defaultStitchCounterName
        )
    }

    var displayRowCounterName: String {
        displayCounterName(
            rowCounterName,
            defaultName: StitchProject.defaultRowCounterName
        )
    }

    private func displayCounterName(_ name: String, defaultName: String) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? defaultName : trimmedName
    }
}
