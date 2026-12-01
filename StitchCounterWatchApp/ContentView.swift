import SwiftUI
import WatchKit

struct ContentView: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.projects) { project in
                    NavigationLink {
                        WatchProjectView(projectID: project.id)
                    } label: {
                        WatchProjectRow(project: project)
                    }
                }
                .onDelete(perform: deleteProjects)

                Button(action: addProject) {
                    Label("Agregar proyecto", systemImage: "plus")
                }

                if store.canUndo {
                    Button(action: undo) {
                        Label("Deshacer", systemImage: "arrow.uturn.backward")
                    }
                }
            }
            .navigationTitle("Proyectos")
            .overlay {
                if store.projects.isEmpty {
                    WatchEmptyState(addAction: addProject)
                }
            }
        }
    }

    private func addProject() {
        store.addProject()
        WKInterfaceDevice.current().play(.click)
    }

    private func undo() {
        store.undo()
        WKInterfaceDevice.current().play(.success)
    }

    private func deleteProjects(at offsets: IndexSet) {
        for index in offsets {
            store.deleteProject(id: store.projects[index].id)
        }
        WKInterfaceDevice.current().play(.success)
    }
}

private struct WatchProjectRow: View {
    let project: StitchProject

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(project.displayName)
                .font(.headline)
                .lineLimit(1)

            Text("\(project.displayRowCounterName) \(project.rowCount) · \(project.displayStitchCounterName) \(project.stitchCount)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 2)
    }
}

private struct WatchEmptyState: View {
    let addAction: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Todavía no hay proyectos")
                .font(.headline)
                .multilineTextAlignment(.center)

            Text("Agregá uno acá o en el iPhone.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Agregar", action: addAction)
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(.background)
    }
}

private struct WatchProjectView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var resetTarget: CounterID?

    let projectID: StitchProject.ID

    var body: some View {
        Group {
            if let project = store.project(id: projectID) {
                TabView {
                    // Las páginas siguen el orden de los contadores en el
                    // iPhone. Los extra se agregan y se quitan allá; acá solo
                    // se cuentan.
                    ForEach(counters(of: project), id: \.self) { counter in
                        WatchCounterView(
                            title: project.displayName(of: counter),
                            value: project.count(of: counter) ?? 0,
                            tint: StitchColors.accent(for: counter, in: project),
                            detail: goalDetail(for: counter, in: project),
                            minusAction: { store.adjustCount(for: projectID, counter: counter, by: -1) },
                            plusAction: { store.adjustCount(for: projectID, counter: counter, by: 1) },
                            resetAction: { resetTarget = counter }
                        )
                    }
                }
                .watchPageStyleIfAvailable()
                .navigationTitle(project.displayName)
            } else {
                Text("Proyecto no encontrado")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .alert(
            resetTitle,
            isPresented: Binding(
                get: { resetTarget != nil },
                set: { if !$0 { resetTarget = nil } }
            ),
            presenting: resetTarget
        ) { counter in
            Button("Reiniciar", role: .destructive) {
                store.updateCount(for: projectID, counter: counter, count: 0)
                WKInterfaceDevice.current().play(.success)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("¿Querés volver a cero?")
        }
    }

    private func counters(of project: StitchProject) -> [CounterID] {
        project.blocks.compactMap { block -> CounterID? in
            if case .counter(let counter) = block { return counter }
            return nil
        }
    }

    /// Lo que falta para el objetivo, debajo del número.
    private func goalDetail(for counter: CounterID, in project: StitchProject) -> String? {
        guard let progress = project.progress(of: counter) else { return nil }
        if progress.isDone {
            return "¡Objetivo cumplido!"
        }
        return "Faltan \(progress.remaining) · \(progress.percent) %"
    }

    private var resetTitle: String {
        guard let resetTarget, let project = store.project(id: projectID) else {
            return "Reiniciar"
        }
        return "Reiniciar \(project.displayName(of: resetTarget).lowercased())"
    }
}

private extension View {
    @ViewBuilder
    func watchPageStyleIfAvailable() -> some View {
        if #available(watchOS 10.0, *) {
            tabViewStyle(.verticalPage)
        } else {
            self
        }
    }
}

private struct WatchCounterView: View {
    let title: String
    let value: Int
    let tint: Color
    /// Una línea chica debajo del número, para el objetivo de vueltas.
    var detail: String? = nil
    let minusAction: () -> Void
    let plusAction: () -> Void
    let resetAction: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            // La pagina del TabView llega hasta el borde superior, debajo de la
            // barra con el nombre del proyecto. Este aire evita que el titulo
            // del contador quede pisado por ella.
            Spacer(minLength: 22)

            Text(title)
                .font(.headline)
                .foregroundStyle(StitchColors.softTerracotta)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(value.formatted())
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .accessibilityLabel("\(title): \(value)")

            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            HStack(spacing: 12) {
                CircleButton(symbol: "minus", fill: StitchColors.lavender, ink: StitchColors.text) {
                    guard value > 0 else {
                        WKInterfaceDevice.current().play(.failure)
                        return
                    }
                    minusAction()
                    WKInterfaceDevice.current().play(.click)
                }
                .accessibilityLabel("Restar \(title.lowercased())")

                CircleButton(symbol: "plus", fill: tint, ink: .white) {
                    plusAction()
                    WKInterfaceDevice.current().play(.click)
                }
                .accessibilityLabel("Sumar \(title.lowercased())")
            }

            Button(action: resetAction) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StitchColors.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(StitchColors.softTerracotta)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reiniciar \(title.lowercased())")

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
    }
}

/// Boton redondo y solido, el mismo gesto visual que los del iPhone. En watchOS
/// `.tint` solo pinta el glifo de un boton con borde, no su relleno, asi que el
/// color de la app se pone a mano.
private struct CircleButton: View {
    let symbol: String
    let fill: Color
    let ink: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .frame(width: 46, height: 46)
                .background(fill)
                .foregroundStyle(ink)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
