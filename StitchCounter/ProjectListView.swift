import SwiftUI

struct ProjectListView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var path: [StitchProject.ID] = []
    @State private var projectPendingDeletion: StitchProject?
    /// `nil` muestra todos.
    @State private var statusFilter: StitchProject.Status?

    /// En iPhone el alto compacto significa apaisado.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isLandscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                StitchColors.background
                    .ignoresSafeArea()

                // Un solo scroll para encabezado y lista: antes el encabezado
                // quedaba fijo afuera y en apaisado se comía media pantalla.
                //
                // Sin GeometryReader a propósito. Envolviendo este ScrollView,
                // al rotar cambiaba la geometría y el LazyVStack de adentro
                // soltaba sus celdas sin volver a crearlas: las filas quedaban
                // en blanco. El size class del entorno responde lo mismo sin
                // medir nada.
                ScrollView {
                    VStack(spacing: isLandscape ? 14 : 22) {
                        header(isLandscape: isLandscape)

                        if store.projects.isEmpty {
                            emptyState
                        } else {
                            projectList
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, isLandscape ? 6 : 18)
                    .padding(.bottom, 20)
                }
            }
            // Sin título en la barra: el encabezado ya dice "StitchCounter" y
            // "Proyectos" justo debajo, y repetirlo arriba solo agrega una
            // franja más en una pantalla que se lee de un vistazo.
            .navigationBarTitleDisplayMode(.inline)
            // Sin fondo de barra: al scrollear, iOS le pone un material
            // difuminado y una línea divisoria, y esa franja corta el crema.
            // Oculto, el fondo de la app sigue de largo y los botones —que
            // traen su propia cápsula— se leen igual sobre el contenido.
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    UndoButton()
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: addProject) {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Agregar proyecto")
                }
            }
            .navigationDestination(for: StitchProject.ID.self) { projectID in
                ProjectDetailView(projectID: projectID)
            }
            .alert(item: $projectPendingDeletion) { project in
                Alert(
                    title: Text("Borrar proyecto"),
                    message: Text("¿Querés borrar \"\(project.displayName)\" y su contador?"),
                    primaryButton: .destructive(Text("Borrar")) {
                        store.deleteProject(id: project.id)
                        Haptics.completed()
                    },
                    secondaryButton: .cancel(Text("Cancelar"))
                )
            }
        }
        .tint(StitchColors.terracotta)
    }

    private func header(isLandscape: Bool) -> some View {
        VStack(spacing: isLandscape ? 10 : 14) {
            VStack(spacing: 6) {
                Text("StitchCounter")
                    .font(.system(
                        size: isLandscape ? 24 : 34,
                        weight: .bold,
                        design: .rounded
                    ))
                    .foregroundColor(StitchColors.text)

                // La barra de navegación ya dice "Proyectos"; de costado el
                // alto vale más que repetirlo.
                if !isLandscape {
                    Text("Proyectos")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundColor(StitchColors.secondaryText)
                }
            }

            Button(action: addProject) {
                Label("Agregar proyecto", systemImage: "plus")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, isLandscape ? 10 : 14)
                    .background(StitchColors.dustyRose)
                    .foregroundColor(.white)
                    .cornerRadius(18)
            }
            .accessibilityLabel("Agregar proyecto")
        }
    }

    /// El filtro solo aparece cuando hay algo para filtrar: mientras todos los
    /// proyectos estén en progreso, la lista se ve como siempre. Si ya hay un
    /// filtro elegido se queda, para que no desaparezca bajo el dedo.
    private var showsStatusFilter: Bool {
        statusFilter != nil || store.projects.contains { $0.status != .inProgress }
    }

    /// Los favoritos primero; dentro de cada grupo, el orden de siempre.
    private var visibleProjects: [StitchProject] {
        let filtered = store.projects.filter { project in
            statusFilter.map { project.status == $0 } ?? true
        }
        return filtered.filter(\.isFavorite) + filtered.filter { !$0.isFavorite }
    }

    @ViewBuilder
    private var projectList: some View {
        VStack(spacing: 14) {
            if showsStatusFilter {
                StatusFilter(selection: $statusFilter)
            }

            if visibleProjects.isEmpty {
                Text("No hay proyectos en este estado")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundColor(StitchColors.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(visibleProjects) { project in
                        ProjectRow(
                            project: project,
                            favoriteAction: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.toggleFavorite(for: project.id)
                                }
                            },
                            deleteAction: {
                                projectPendingDeletion = project
                            }
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("Todavía no hay proyectos")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundColor(StitchColors.text)

            Text("Agregá uno para empezar a contar puntos y vueltas.")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(StitchColors.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 18)
        .background(StitchColors.card)
        .cornerRadius(24)
        .shadow(color: StitchColors.shadow, radius: 12, x: 0, y: 6)
    }

    private func addProject() {
        let project = store.addProject()
        path.append(project.id)
    }
}

private struct StatusFilter: View {
    @Binding var selection: StitchProject.Status?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("Todos", isSelected: selection == nil) {
                    selection = nil
                }

                ForEach(StitchProject.Status.allCases) { status in
                    chip(status.label, isSelected: selection == status) {
                        selection = status
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(
        _ title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2), action)
        } label: {
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(isSelected ? StitchColors.dustyRose : StitchColors.card)
                .foregroundColor(isSelected ? .white : StitchColors.text)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ProjectRow: View {
    let project: StitchProject
    let favoriteAction: () -> Void
    let deleteAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: project.id) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if project.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(StitchColors.terracotta)
                                    .accessibilityLabel("Favorito")
                            }

                            Text(project.displayName)
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                                .foregroundColor(StitchColors.text)
                                .lineLimit(2)
                        }

                        HStack(spacing: 14) {
                            CounterSummaryLabel(
                                title: project.displayRowCounterName,
                                value: project.rowCount
                            )

                            CounterSummaryLabel(
                                title: project.displayStitchCounterName,
                                value: project.stitchCount
                            )
                        }

                        // Lo de la vista completa aparece solo si se usó: un
                        // proyecto en progreso y sin objetivo se ve como siempre.
                        if project.status != .inProgress {
                            Text(project.status.label)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(StitchColors.lavender)
                                .foregroundColor(StitchColors.text)
                                .clipShape(Capsule())
                        }

                        // El primer objetivo según el orden de la pantalla
                        // del proyecto: el que se dejó más a mano.
                        if let progress = project.firstProgress {
                            ProgressBar(
                                fraction: progress.fraction,
                                color: StitchColors.dustyRose,
                                height: 6
                            )
                            .accessibilityLabel("Progreso: \(progress.percent) %")
                        }
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(StitchColors.secondaryText)
                }
            }
            .buttonStyle(.plain)

            Button(role: .destructive, action: deleteAction) {
                Image(systemName: "trash")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(StitchColors.softTerracotta)
                    .foregroundColor(StitchColors.text)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Borrar \(project.displayName)")
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 18)
        .background(StitchColors.card)
        .cornerRadius(24)
        .shadow(color: StitchColors.shadow, radius: 12, x: 0, y: 6)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 24))
        // Mantener apretado sirve para cualquier proyecto, esté en la vista
        // simple o en la completa: favorito no depende de la vista.
        .contextMenu {
            Button(action: favoriteAction) {
                Label(
                    project.isFavorite ? "Quitar de favoritos" : "Marcar como favorito",
                    systemImage: project.isFavorite ? "star.slash" : "star"
                )
            }

            Button(role: .destructive, action: deleteAction) {
                Label("Borrar", systemImage: "trash")
            }
        }
        .accessibilityAction(
            named: project.isFavorite ? "Quitar de favoritos" : "Marcar como favorito",
            favoriteAction
        )
    }
}

private struct CounterSummaryLabel: View {
    let title: String
    let value: Int

    var body: some View {
        Text("\(title): \(value)")
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundColor(StitchColors.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}
