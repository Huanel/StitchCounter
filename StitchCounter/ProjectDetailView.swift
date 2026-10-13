import SwiftUI

struct ProjectDetailView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var resetTarget: ResetTarget?

    /// En iPhone el alto compacto significa apaisado. Se lee del entorno en vez
    /// de medir la pantalla: es la misma respuesta y no necesita GeometryReader.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let projectID: StitchProject.ID

    private var isLandscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            StitchColors.background
                .ignoresSafeArea()

            if let project = store.project(id: projectID) {
                counterContent(for: project)
            } else {
                missingProjectView
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Sin fondo de barra: al scrollear, iOS le pone un material
        // difuminado y una línea divisoria, y esa franja corta el crema.
        // Oculto, el fondo de la app sigue de largo y los botones —que traen
        // su propia cápsula— se leen igual sobre el contenido.
        .toolbarBackground(.hidden, for: .navigationBar)
        .keepsScreenAwake()
        .onAppear(perform: Haptics.prepare)
        .toolbar {
            // De costado la barra ya ocupa alto con el chevron y el deshacer en
            // las puntas y el medio vacío, así que el nombre va ahí. Va como
            // ítem principal y no como navigationTitle porque el título del
            // sistema queda diminuto: acá lleva el tamaño y la tipografía
            // redondeada del resto de la app.
            if isLandscape {
                ToolbarItem(placement: .principal) {
                    Text(store.project(id: projectID)?.displayName ?? "")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundColor(StitchColors.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            ToolbarItemGroup(placement: .navigationBarTrailing) {
                UndoButton()

                if let project = store.project(id: projectID) {
                    // En la barra y no al lado del nombre: ahí le comía el
                    // ancho y cortaba los nombres largos.
                    if project.viewMode == .complete {
                        FavoriteButton(isFavorite: project.isFavorite) {
                            store.toggleFavorite(for: projectID)
                        }
                    }

                    ViewModeMenu(selection: project.viewMode) { viewMode in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.updateViewMode(for: projectID, viewMode: viewMode)
                        }
                    }
                }
            }

            // El teclado numérico del objetivo no tiene tecla de enviar, y las
            // notas usan el enter para saltar de línea: sin este botón no
            // habría cómo cerrar el teclado sin scrollear.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo", action: dismissKeyboard)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
        }
        .alert(item: $resetTarget) { target in
            let counterName = displayCounterName(for: target)
            return Alert(
                title: Text("Reiniciar \(counterName.lowercased())"),
                message: Text("¿Querés volver \(counterName.lowercased()) a cero?"),
                primaryButton: .destructive(Text("Reiniciar")) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        reset(target)
                    }
                    Haptics.completed()
                },
                secondaryButton: .cancel(Text("Cancelar"))
            )
        }
    }

    private func counterContent(for project: StitchProject) -> some View {
        let isComplete = project.viewMode == .complete

        // Apaisado pone los dos contadores lado a lado en vez de uno debajo del
        // otro: tejiendo querés los dos a mano sin scrollear.
        let counters = isLandscape
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            : AnyLayout(VStackLayout(spacing: 18))

        // El scroll casi nunca hace falta, pero evita que con texto grande o en
        // una pantalla chica el segundo contador quede cortado.
        return GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 24) {
                // Vertical: el nombre va acá y se puede editar tocándolo. De
                // costado vive en la barra de navegación, así que se rota el
                // teléfono para renombrar.
                if !isLandscape {
                    VStack(spacing: 6) {
                        EditableName(
                            placeholder: "Nombre del proyecto",
                            value: project.name,
                            autocapitalization: .words,
                            commit: { store.updateName(for: projectID, name: $0) }
                        )
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundColor(StitchColors.text)
                        .multilineTextAlignment(.center)
                        .accessibilityLabel("Nombre del proyecto")

                        Text("Contador de puntos y vueltas")
                            .font(.system(size: 17, weight: .medium, design: .rounded))
                            .foregroundColor(StitchColors.secondaryText)
                    }
                    .padding(.top, 18)
                }

                counters {
                    CounterCard(
                        title: project.rowCounterName,
                        commitTitle: { store.updateRowCounterName(for: projectID, name: $0) },
                        defaultTitle: StitchProject.defaultRowCounterName,
                        value: project.rowCount,
                        accentColor: StitchColors.dustyRose,
                        goal: isComplete ? project.rowGoal : nil,
                        isCompact: isLandscape,
                        minusAction: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.adjustRowCount(for: projectID, by: -1)
                            }
                        },
                        plusAction: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.adjustRowCount(for: projectID, by: 1)
                            }
                        },
                        resetAction: {
                            resetTarget = .rows
                        }
                    )

                    CounterCard(
                        title: project.stitchCounterName,
                        commitTitle: { store.updateStitchCounterName(for: projectID, name: $0) },
                        defaultTitle: StitchProject.defaultStitchCounterName,
                        value: project.stitchCount,
                        accentColor: StitchColors.sage,
                        isCompact: isLandscape,
                        minusAction: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.adjustStitchCount(for: projectID, by: -1)
                            }
                        },
                        plusAction: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.adjustStitchCount(for: projectID, by: 1)
                            }
                        },
                        resetAction: {
                            resetTarget = .stitches
                        }
                    )
                }
                .padding(.top, isLandscape ? 6 : 0)

                // De costado la pantalla es para contar: el resto de la vista
                // completa vuelve al girar el teléfono.
                if isComplete && !isLandscape {
                    ProjectDetailsCard(
                        project: project,
                        commitRowGoal: { store.updateRowGoal(for: projectID, rowGoal: $0) },
                        selectStatus: { status in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.updateStatus(for: projectID, status: status)
                            }
                        },
                        commitNotes: { store.updateNotes(for: projectID, notes: $0) }
                    )
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.horizontal, isLandscape ? 16 : 22)
            .padding(.bottom, 16)
            // De costado las tarjetas ocupan todo el alto que queda libre en
            // vez de dejar una franja muerta abajo. En vertical el contenido
            // manda y el scroll aparece solo si hace falta.
            .frame(
                minHeight: isLandscape ? proxy.size.height : nil,
                alignment: .top
            )
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private var missingProjectView: some View {
        Text("Proyecto no encontrado")
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .foregroundColor(StitchColors.text)
            .padding()
    }

    private func reset(_ target: ResetTarget) {
        guard let project = store.project(id: projectID) else { return }

        switch target {
        case .rows:
            store.updateCounts(
                for: projectID,
                stitchCount: project.stitchCount,
                rowCount: 0
            )
        case .stitches:
            store.updateCounts(
                for: projectID,
                stitchCount: 0,
                rowCount: project.rowCount
            )
        }
    }

    private func displayCounterName(for target: ResetTarget) -> String {
        guard let project = store.project(id: projectID) else {
            return target.defaultName
        }

        switch target {
        case .rows:
            return project.displayRowCounterName
        case .stitches:
            return project.displayStitchCounterName
        }
    }
}

enum ResetTarget: Identifiable {
    case rows
    case stitches

    var id: String {
        switch self {
        case .rows:
            return "rows"
        case .stitches:
            return "stitches"
        }
    }

    var defaultName: String {
        switch self {
        case .rows:
            return StitchProject.defaultRowCounterName
        case .stitches:
            return StitchProject.defaultStitchCounterName
        }
    }
}

/// Deshace el último cambio. Aparece solo cuando hay algo que deshacer, así que
/// su presencia ya dice que se puede volver atrás.
struct UndoButton: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        if store.canUndo {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.undo()
                }
                Haptics.completed()
            } label: {
                Label("Deshacer", systemImage: "arrow.uturn.backward")
            }
            .accessibilityLabel("Deshacer el último cambio")
        }
    }
}

/// Campo de texto que guarda cuando terminás de escribir, no en cada tecla.
///
/// El binding anterior mandaba cada carácter al store, y cada carácter volvía a
/// codificar la biblioteca entera y a sincronizarla con el reloj. Acá el texto
/// vive local mientras editás y se confirma al salir del campo, al enviar o al
/// dejar la pantalla: un solo guardado por cambio de nombre.
private struct EditableName: View {
    let placeholder: String
    let value: String
    let autocapitalization: TextInputAutocapitalization
    /// Vertical deja que el texto crezca en varias líneas, para las notas.
    var axis: Axis = .horizontal
    var keyboardType: UIKeyboardType = .default
    let commit: (String) -> Void

    @State private var draft: String = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        TextField(placeholder, text: $draft, axis: axis)
            .textInputAutocapitalization(autocapitalization)
            .keyboardType(keyboardType)
            .submitLabel(.done)
            .focused($isEditing)
            .onAppear { draft = value }
            .onChange(of: value) { newValue in
                // Cambio de afuera (una sincronización desde el reloj): se
                // adopta solo si no lo estás editando, para no pisarte el texto.
                if !isEditing {
                    draft = newValue
                }
            }
            .onChange(of: isEditing) { editing in
                if !editing { save() }
            }
            .onSubmit(save)
            .onDisappear(perform: save)
    }

    private func save() {
        guard draft != value else { return }
        commit(draft)
    }
}

struct CounterCard: View {
    let title: String
    let commitTitle: (String) -> Void
    let defaultTitle: String
    let value: Int
    let accentColor: Color
    /// Objetivo a mostrar como barra de progreso. `nil` deja la tarjeta como
    /// en la vista simple.
    var goal: Int? = nil
    /// Apaisado: la tarjeta comparte el ancho con la otra y hay menos alto, así
    /// que encoge el número y los botones en vez de recortarse.
    var isCompact: Bool = false
    let minusAction: () -> Void
    let plusAction: () -> Void
    let resetAction: () -> Void

    private var displayTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle.isEmpty ? defaultTitle : trimmedTitle
    }

    var body: some View {
        VStack(spacing: isCompact ? 12 : 18) {
            EditableName(
                placeholder: defaultTitle,
                value: title,
                autocapitalization: .sentences,
                commit: commitTitle
            )
            .font(.system(size: 24, weight: .semibold, design: .rounded))
            .foregroundColor(StitchColors.text)
            .multilineTextAlignment(.center)
            .accessibilityLabel("Nombre de \(defaultTitle.lowercased())")

            Text("\(value)")
                .font(.system(size: isCompact ? 62 : 76, weight: .bold, design: .rounded))
                .foregroundColor(StitchColors.text)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .id(value)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("\(displayTitle): \(value)")

            if let goal, goal > 0 {
                GoalProgress(value: value, goal: goal, accentColor: accentColor)
                    .transition(.opacity)
            }

            HStack(spacing: isCompact ? 16 : 22) {
                RoundCounterButton(
                    symbol: "-",
                    backgroundColor: StitchColors.lavender,
                    foregroundColor: StitchColors.text,
                    diameter: isCompact ? 72 : 76,
                    // En cero el toque no cambia nada: hay que poder notar la
                    // diferencia entre "llegué al fondo" y "no registró".
                    isBlocked: value == 0,
                    action: minusAction
                )
                .accessibilityLabel("Restar \(displayTitle.lowercased())")

                RoundCounterButton(
                    symbol: "+",
                    backgroundColor: accentColor,
                    foregroundColor: .white,
                    diameter: isCompact ? 72 : 76,
                    action: plusAction
                )
                .accessibilityLabel("Sumar \(displayTitle.lowercased())")
            }

            Button(action: resetAction) {
                Text("Reiniciar \(displayTitle.lowercased())")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(StitchColors.softTerracotta)
                    .foregroundColor(StitchColors.text)
                    .cornerRadius(18)
            }
            .accessibilityLabel("Reiniciar \(displayTitle.lowercased())")
        }
        .frame(maxWidth: .infinity, maxHeight: isCompact ? .infinity : nil)
        .padding(.vertical, isCompact ? 16 : 24)
        .padding(.horizontal, 18)
        .background(StitchColors.card)
        .cornerRadius(28)
        .shadow(color: StitchColors.shadow, radius: 12, x: 0, y: 6)
    }
}

/// Elige entre la vista simple y la completa, como el selector de la
/// calculadora. El ícono muestra la vista actual.
struct ViewModeMenu: View {
    let selection: StitchProject.ViewMode
    let select: (StitchProject.ViewMode) -> Void

    var body: some View {
        Menu {
            Picker("Vista", selection: Binding(get: { selection }, set: select)) {
                ForEach(StitchProject.ViewMode.allCases) { viewMode in
                    Label(viewMode.label, systemImage: viewMode.symbolName)
                        .tag(viewMode)
                }
            }
        } label: {
            Label("Vista", systemImage: selection.symbolName)
        }
        .accessibilityLabel("Vista \(selection.label.lowercased())")
        .accessibilityHint("Cambia entre la vista simple y la completa")
    }
}

private extension StitchProject.ViewMode {
    var symbolName: String {
        switch self {
        case .simple:
            return "square.split.1x2"
        case .complete:
            return "list.bullet.rectangle"
        }
    }
}

struct FavoriteButton: View {
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.counted()
            withAnimation(.easeInOut(duration: 0.18)) {
                action()
            }
        } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
        }
        .accessibilityLabel(isFavorite ? "Quitar de favoritos" : "Marcar como favorito")
    }
}

/// Barra de progreso con las puntas redondeadas del resto de la app. La de
/// sistema es finita y gris, y sobre el crema casi no se ve.
struct ProgressBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(StitchColors.background)

                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: height)
    }
}

private struct GoalProgress: View {
    let value: Int
    let goal: Int
    let accentColor: Color

    private var fraction: Double {
        min(1, Double(value) / Double(goal))
    }

    private var summary: String {
        if value >= goal {
            return "¡Objetivo cumplido! \(value) de \(goal)"
        }
        return "\(value) de \(goal) · \(Int((fraction * 100).rounded())) %"
    }

    var body: some View {
        VStack(spacing: 6) {
            ProgressBar(fraction: fraction, color: accentColor)

            Text(summary)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(StitchColors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }
}

/// Lo que la vista completa agrega debajo de los contadores.
private struct ProjectDetailsCard: View {
    let project: StitchProject
    let commitRowGoal: (Int?) -> Void
    let selectStatus: (StitchProject.Status) -> Void
    let commitNotes: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            section("Objetivo de \(project.displayRowCounterName.lowercased())") {
                HStack(spacing: 10) {
                    EditableName(
                        placeholder: "Sin objetivo",
                        value: project.rowGoal.map(String.init) ?? "",
                        autocapitalization: .never,
                        keyboardType: .numberPad,
                        // Vacío, cero o algo que no es un número: sin objetivo.
                        commit: { commitRowGoal(Int($0.filter(\.isNumber))) }
                    )
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundColor(StitchColors.text)
                    .accessibilityLabel("Objetivo de \(project.displayRowCounterName.lowercased())")

                    if project.rowGoal != nil {
                        Button {
                            commitRowGoal(nil)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundColor(StitchColors.secondaryText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Quitar objetivo")
                    }
                }
                .fieldBackground()
            }

            section("Estado") {
                Picker(
                    "Estado",
                    selection: Binding(get: { project.status }, set: selectStatus)
                ) {
                    ForEach(StitchProject.Status.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
                .pickerStyle(.segmented)
            }

            section("Notas") {
                EditableName(
                    placeholder: "Lana, aguja, patrón…",
                    value: project.notes,
                    autocapitalization: .sentences,
                    axis: .vertical,
                    commit: commitNotes
                )
                .lineLimit(3...10)
                .font(.system(size: 17, weight: .regular, design: .rounded))
                .foregroundColor(StitchColors.text)
                .accessibilityLabel("Notas del proyecto")
                .fieldBackground()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .background(StitchColors.card)
        .cornerRadius(28)
        .shadow(color: StitchColors.shadow, radius: 12, x: 0, y: 6)
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(StitchColors.secondaryText)

            content()
        }
    }
}

private extension View {
    func fieldBackground() -> some View {
        padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(StitchColors.background)
            .cornerRadius(16)
    }
}

struct RoundCounterButton: View {
    let symbol: String
    let backgroundColor: Color
    let foregroundColor: Color
    var diameter: CGFloat = 76
    var isBlocked: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            if isBlocked {
                Haptics.blocked()
            } else {
                Haptics.counted()
            }
            action()
        } label: {
            Text(symbol)
                .font(.system(size: diameter * 0.5, weight: .bold, design: .rounded))
                .frame(width: diameter, height: diameter)
                .background(backgroundColor)
                .foregroundColor(foregroundColor)
                .clipShape(Circle())
        }
    }
}

/// Mantiene la pantalla encendida mientras el contador está a la vista.
///
/// Tejiendo pasan minutos entre toque y toque, y el teléfono se apaga justo a
/// mitad de una vuelta. El temporizador vuelve a su comportamiento normal al
/// salir de la pantalla, así que la app no deja el teléfono despierto de fondo.
private struct KeepsScreenAwake: ViewModifier {
    func body(content: Content) -> some View {
        content
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

private extension View {
    func keepsScreenAwake() -> some View {
        modifier(KeepsScreenAwake())
    }
}
