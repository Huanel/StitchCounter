import Foundation

struct StitchProject: Identifiable, Codable, Equatable {
    static let defaultRowCounterName = "Vueltas"
    static let defaultStitchCounterName = "Puntos"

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
    /// Cuántas vueltas lleva el proyecto terminado. `nil` es sin objetivo.
    var rowGoal: Int?
    var status: Status
    var isFavorite: Bool
    var viewMode: ViewMode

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
        case status
        case isFavorite
        case viewMode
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
        status: Status = .inProgress,
        isFavorite: Bool = false,
        viewMode: ViewMode = .simple,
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
        self.status = status
        self.isFavorite = isFavorite
        self.viewMode = viewMode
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
        // Un valor desconocido (de una versión futura) cae al default en vez
        // de hacer fallar la lectura de toda la biblioteca.
        status = (try? container.decodeIfPresent(Status.self, forKey: .status)) ?? .inProgress
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        viewMode = (try? container.decodeIfPresent(ViewMode.self, forKey: .viewMode)) ?? .simple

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
