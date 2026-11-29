import SwiftUI

struct ProjectDetailView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var pendingAlert: CounterAlert?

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
                    // ancho y cortaba los nombres largos. Va en las dos vistas.
                    FavoriteButton(isFavorite: project.isFavorite) {
                        store.toggleFavorite(for: projectID)
                    }

                    ViewModeMenu(
                        selection: project.viewMode,
                        progressTitle: progressTitle(for: project),
                        progressPlacement: project.progressPlacement,
                        select: { viewMode in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.updateViewMode(for: projectID, viewMode: viewMode)
                            }
                        },
                        selectPlacement: movePlacement
                    )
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
        .alert(item: $pendingAlert) { makeAlert(for: $0) }
    }

    private func counterContent(for project: StitchProject) -> some View {
        let isComplete = project.viewMode == .complete

        // El scroll casi nunca hace falta, pero evita que con texto grande, en
        // una pantalla chica o con contadores extra alguno quede cortado.
        return GeometryReader { proxy in
            ScrollView {
                VStack(spacing: isLandscape ? 12 : 24) {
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

                if project.progressPlacement == .top {
                    progressSection(for: project)
                }

                countersSection(for: project)
                    .padding(.top, isLandscape ? 6 : 0)

                // De costado la pantalla es para contar: agregar contadores y
                // el resto de la vista completa vuelven al girar el teléfono.
                if !isLandscape && project.canAddExtraCounter {
                    AddCounterButton {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            _ = store.addExtraCounter(for: projectID)
                        }
                        Haptics.counted()
                    }
                }

                if project.progressPlacement == .bottom {
                    progressSection(for: project)
                }

                if isComplete && !isLandscape {
                    ProjectDetailsCard(
                        project: project,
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

    // MARK: - Objetivo de vueltas

    @ViewBuilder
    private func progressSection(for project: StitchProject) -> some View {
        if isLandscape {
            // De costado no se edita el objetivo: solo se ve cuánto falta, en
            // una franja finita para no robarle alto a los contadores.
            if project.rowGoal != nil {
                CompactRowProgress(project: project)
                    .transition(.opacity)
            }
        } else {
            RowGoalCard(
                project: project,
                commitRowGoal: { store.updateRowGoal(for: projectID, rowGoal: $0) },
                selectPlacement: movePlacement
            )
            .transition(.opacity)
        }
    }

    private func movePlacement(_ placement: StitchProject.ProgressPlacement) {
        withAnimation(.easeInOut(duration: 0.25)) {
            store.updateProgressPlacement(for: projectID, placement: placement)
        }
    }

    private func progressTitle(for project: StitchProject) -> String {
        "Objetivo de \(project.displayRowCounterName.lowercased())"
    }

    // MARK: - Contadores

    @ViewBuilder
    private func countersSection(for project: StitchProject) -> some View {
        let slots = CounterSlot.all(for: project)

        if isLandscape {
            // Apaisado pone los contadores lado a lado en vez de uno debajo del
            // otro: tejiendo querés los dos a mano sin scrollear. Con extras van
            // de a dos por fila, que más angostos no entran los botones.
            VStack(spacing: 16) {
                ForEach(slots.chunked(by: 2), id: \.first) { row in
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(row) { slot in
                            counterCard(for: slot, in: project)
                        }
                    }
                }
            }
        } else {
            VStack(spacing: 18) {
                ForEach(slots) { slot in
                    counterCard(for: slot, in: project)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
            }
        }
    }

    @ViewBuilder
    private func counterCard(for slot: CounterSlot, in project: StitchProject) -> some View {
        switch slot {
        case .rows:
            CounterCard(
                title: project.rowCounterName,
                commitTitle: { store.updateRowCounterName(for: projectID, name: $0) },
                defaultTitle: StitchProject.defaultRowCounterName,
                value: project.rowCount,
                accentColor: StitchColors.dustyRose,
                isCompact: isLandscape,
                minusAction: { adjust(slot, by: -1) },
                plusAction: { adjust(slot, by: 1) },
                resetAction: { pendingAlert = .reset(slot) }
            )

        case .stitches:
            CounterCard(
                title: project.stitchCounterName,
                commitTitle: { store.updateStitchCounterName(for: projectID, name: $0) },
                defaultTitle: StitchProject.defaultStitchCounterName,
                value: project.stitchCount,
                accentColor: StitchColors.sage,
                isCompact: isLandscape,
                minusAction: { adjust(slot, by: -1) },
                plusAction: { adjust(slot, by: 1) },
                resetAction: { pendingAlert = .reset(slot) }
            )

        case .extra(let counterID):
            if let index = project.extraCounters.firstIndex(where: { $0.id == counterID }) {
                let counter = project.extraCounters[index]
                // Quitar se hace de pie, con espacio para leer el aviso.
                let removeAction: (() -> Void)? = isLandscape
                    ? nil
                    : { pendingAlert = .remove(counterID) }
                CounterCard(
                    title: counter.name,
                    commitTitle: { name in
                        store.updateExtraCounterName(
                            for: projectID,
                            counterID: counterID,
                            name: name
                        )
                    },
                    defaultTitle: ExtraCounter.defaultName,
                    value: counter.count,
                    accentColor: StitchColors.extraCounterAccent(at: index),
                    isCompact: isLandscape,
                    minusAction: { adjust(slot, by: -1) },
                    plusAction: { adjust(slot, by: 1) },
                    resetAction: { pendingAlert = .reset(slot) },
                    removeAction: removeAction
                )
            }
        }
    }

    private func adjust(_ slot: CounterSlot, by amount: Int) {
        withAnimation(.easeInOut(duration: 0.18)) {
            switch slot {
            case .rows:
                store.adjustRowCount(for: projectID, by: amount)
            case .stitches:
                store.adjustStitchCount(for: projectID, by: amount)
            case .extra(let counterID):
                store.adjustExtraCounter(for: projectID, counterID: counterID, by: amount)
            }
        }
    }

    // MARK: - Avisos

    private func makeAlert(for alert: CounterAlert) -> Alert {
        switch alert {
        case .reset(let slot):
            let counterName = displayCounterName(for: slot).lowercased()
            return Alert(
                title: Text("Reiniciar \(counterName)"),
                message: Text("¿Querés volver \(counterName) a cero?"),
                primaryButton: .destructive(Text("Reiniciar")) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        reset(slot)
                    }
                    Haptics.completed()
                },
                secondaryButton: .cancel(Text("Cancelar"))
            )

        case .remove(let counterID):
            let counterName = displayCounterName(for: .extra(counterID))
            return Alert(
                title: Text("Quitar \(counterName.lowercased())"),
                message: Text("Se borra el contador y lo que llevaba contado. Podés recuperarlo con deshacer."),
                primaryButton: .destructive(Text("Quitar")) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.removeExtraCounter(for: projectID, counterID: counterID)
                    }
                    Haptics.completed()
                },
                secondaryButton: .cancel(Text("Cancelar"))
            )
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

    private func reset(_ slot: CounterSlot) {
        switch slot {
        case .rows:
            store.updateRowCount(for: projectID, rowCount: 0)
        case .stitches:
            store.updateStitchCount(for: projectID, stitchCount: 0)
        case .extra(let counterID):
            store.updateExtraCounterCount(for: projectID, counterID: counterID, count: 0)
        }
    }

    private func displayCounterName(for slot: CounterSlot) -> String {
        guard let project = store.project(id: projectID) else {
            return slot.defaultName
        }

        switch slot {
        case .rows:
            return project.displayRowCounterName
        case .stitches:
            return project.displayStitchCounterName
        case .extra(let counterID):
            return project.extraCounters.first { $0.id == counterID }?.displayName
                ?? ExtraCounter.defaultName
        }
    }
}

/// Cada contador que se ve en la pantalla de un proyecto, en orden: los dos de
/// siempre y después los extra.
enum CounterSlot: Hashable, Identifiable {
    case rows
    case stitches
    case extra(ExtraCounter.ID)

    var id: Self { self }

    var defaultName: String {
        switch self {
        case .rows:
            return StitchProject.defaultRowCounterName
        case .stitches:
            return StitchProject.defaultStitchCounterName
        case .extra:
            return ExtraCounter.defaultName
        }
    }

    static func all(for project: StitchProject) -> [CounterSlot] {
        [.rows, .stitches] + project.extraCounters.map { .extra($0.id) }
    }
}

/// Lo que puede preguntar la pantalla antes de tocar un contador. Va en un solo
/// tipo porque dos `.alert` sobre la misma vista se pisan entre sí.
private enum CounterAlert: Identifiable {
    case reset(CounterSlot)
    case remove(ExtraCounter.ID)

    var id: String {
        switch self {
        case .reset(let slot):
            return "reset-\(slot)"
        case .remove(let counterID):
            return "remove-\(counterID)"
        }
    }
}

private extension Array {
    /// Parte la lista en tramos de `size`; el último puede quedar más corto.
    func chunked(by size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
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
    /// Apaisado: la tarjeta comparte el ancho con la otra y hay menos alto, así
    /// que encoge el número y los botones en vez de recortarse.
    var isCompact: Bool = false
    let minusAction: () -> Void
    let plusAction: () -> Void
    let resetAction: () -> Void
    /// Solo los contadores extra se pueden quitar; Vueltas y Puntos son fijos.
    var removeAction: (() -> Void)? = nil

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

            HStack(spacing: 10) {
                Button(action: resetAction) {
                    Text("Reiniciar \(displayTitle.lowercased())")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(StitchColors.softTerracotta)
                        .foregroundColor(StitchColors.text)
                        .cornerRadius(18)
                }
                .accessibilityLabel("Reiniciar \(displayTitle.lowercased())")

                if let removeAction {
                    Button(action: removeAction) {
                        Image(systemName: "trash")
                            .font(.system(size: 15, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(StitchColors.lavender)
                            .foregroundColor(StitchColors.text)
                            .cornerRadius(18)
                    }
                    .accessibilityLabel("Quitar \(displayTitle.lowercased())")
                }
            }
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
/// calculadora, y dónde va la tarjeta del objetivo. El ícono muestra la vista
/// actual. Es la única forma de volver a mostrar la tarjeta si se ocultó.
struct ViewModeMenu: View {
    let selection: StitchProject.ViewMode
    let progressTitle: String
    let progressPlacement: StitchProject.ProgressPlacement
    let select: (StitchProject.ViewMode) -> Void
    let selectPlacement: (StitchProject.ProgressPlacement) -> Void

    var body: some View {
        Menu {
            Section("Vista") {
                Picker("Vista", selection: Binding(get: { selection }, set: select)) {
                    ForEach(StitchProject.ViewMode.allCases) { viewMode in
                        Label(viewMode.label, systemImage: viewMode.symbolName)
                            .tag(viewMode)
                    }
                }
            }

            Section(progressTitle) {
                ProgressPlacementPicker(
                    selection: progressPlacement,
                    select: selectPlacement
                )
            }
        } label: {
            Label("Vista", systemImage: selection.symbolName)
        }
        .accessibilityLabel("Vista \(selection.label.lowercased())")
        .accessibilityHint("Cambia entre la vista simple y la completa, y dónde va el objetivo")
    }
}

private struct ProgressPlacementPicker: View {
    let selection: StitchProject.ProgressPlacement
    let select: (StitchProject.ProgressPlacement) -> Void

    var body: some View {
        Picker("Objetivo", selection: Binding(get: { selection }, set: select)) {
            ForEach(StitchProject.ProgressPlacement.allCases) { placement in
                Label(placement.label, systemImage: placement.symbolName)
                    .tag(placement)
            }
        }
    }
}

private extension StitchProject.ProgressPlacement {
    var symbolName: String {
        switch self {
        case .top:
            return "arrow.up.to.line"
        case .bottom:
            return "arrow.down.to.line"
        case .hidden:
            return "eye.slash"
        }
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

/// El objetivo de vueltas: se carga acá mismo y muestra cuánto falta y qué
/// porcentaje va hecho. Desde su menú se manda arriba, abajo o se oculta.
private struct RowGoalCard: View {
    let project: StitchProject
    let commitRowGoal: (Int?) -> Void
    let selectPlacement: (StitchProject.ProgressPlacement) -> Void

    private var title: String {
        "Objetivo de \(project.displayRowCounterName.lowercased())"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(StitchColors.secondaryText)

                Spacer(minLength: 8)

                Menu {
                    ProgressPlacementPicker(
                        selection: project.progressPlacement,
                        select: selectPlacement
                    )
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(StitchColors.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(StitchColors.background)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Mover el objetivo")
                .accessibilityHint("Arriba, abajo u oculto")
            }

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
                .accessibilityLabel(title)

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

            if let summary = RowGoalSummary(project: project) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(summary.headline)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(StitchColors.text)

                        Spacer(minLength: 8)

                        Text("\(summary.percent) %")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(StitchColors.dustyRose)
                            .monospacedDigit()
                    }

                    ProgressBar(fraction: summary.fraction, color: StitchColors.dustyRose)

                    Text(summary.detail)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(StitchColors.secondaryText)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary.spoken)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 20)
        .padding(.horizontal, 18)
        .background(StitchColors.card)
        .cornerRadius(28)
        .shadow(color: StitchColors.shadow, radius: 12, x: 0, y: 6)
    }
}

/// La franja de progreso de costado: barra y cuánto falta, sin edición.
private struct CompactRowProgress: View {
    let project: StitchProject

    var body: some View {
        if let summary = RowGoalSummary(project: project) {
            HStack(spacing: 14) {
                ProgressBar(fraction: summary.fraction, color: StitchColors.dustyRose)

                Text("\(summary.headline) · \(summary.percent) %")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(StitchColors.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .background(StitchColors.card)
            .cornerRadius(20)
            .shadow(color: StitchColors.shadow, radius: 8, x: 0, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.spoken)
        }
    }
}

/// Los textos del progreso, armados en un solo lugar para que la tarjeta y la
/// franja de costado digan lo mismo.
private struct RowGoalSummary {
    let fraction: Double
    let percent: Int
    let headline: String
    let detail: String
    let spoken: String

    init?(project: StitchProject) {
        guard let goal = project.rowGoal,
              let fraction = project.rowProgress,
              let percent = project.rowProgressPercent,
              let remaining = project.rowsRemaining else {
            return nil
        }

        let rowName = project.displayRowCounterName.lowercased()
        let detail = "\(project.rowCount) de \(goal) \(rowName)"
        self.fraction = fraction
        self.percent = percent
        self.detail = detail

        if remaining == 0 {
            headline = "¡Objetivo cumplido!"
            spoken = "Objetivo cumplido: \(detail)"
        } else {
            // "Falta"/"Faltan" sin el nombre del contador: el nombre se puede
            // cambiar y no hay forma segura de ponerlo en singular.
            let headline = remaining == 1 ? "Falta 1" : "Faltan \(remaining)"
            self.headline = headline
            spoken = "\(headline) \(rowName), \(percent) por ciento. \(detail)"
        }
    }
}

/// Suma un contador más al proyecto. Va punteado para que se lea como un lugar
/// libre y no como otro contador.
private struct AddCounterButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Agregar contador", systemImage: "plus")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundColor(StitchColors.secondaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(
                            StitchColors.secondaryText.opacity(0.5),
                            style: StrokeStyle(lineWidth: 2, dash: [7, 6])
                        )
                )
        }
        .buttonStyle(.plain)
    }
}

/// Lo que la vista completa agrega debajo de los contadores.
private struct ProjectDetailsCard: View {
    let project: StitchProject
    let selectStatus: (StitchProject.Status) -> Void
    let commitNotes: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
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
