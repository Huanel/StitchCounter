import SwiftUI
import UniformTypeIdentifiers

struct ProjectDetailView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var pendingAlert: CounterAlert?

    /// El contador cuyo objetivo se está editando, y lo que se lleva escrito.
    @State private var goalEditing: CounterID?
    @State private var goalDraft = ""

    /// Lo que se está arrastrando. Las piezas sobre las que pasa lo usan para
    /// saber qué mover; al soltar se olvida.
    @State private var dragging: ProjectBlock?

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
                    // En otra vista que el aviso de reiniciar: dos `.alert`
                    // sobre la misma vista se pisan entre sí.
                    .alert(
                        goalAlertTitle,
                        isPresented: isEditingGoal,
                        presenting: goalEditing,
                        actions: { goalAlertActions(for: $0) },
                        message: { _ in
                            Text("Se muestra cuánto falta y el porcentaje hecho. Mantené apretada la barrita para moverla.")
                        }
                    )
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

                    ViewModeMenu(selection: project.viewMode) { viewMode in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.updateViewMode(for: projectID, viewMode: viewMode)
                        }
                    }
                }
            }

            // Las notas usan el enter para saltar de línea: sin este botón no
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
                VStack(spacing: isLandscape ? 12 : 18) {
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
                    .padding(.bottom, 6)
                }

                if isLandscape {
                    landscapeBlocks(for: project)
                        .padding(.top, 6)
                } else {
                    portraitBlocks(for: project)

                    // De costado la pantalla es para contar: agregar contadores
                    // y el resto de la vista completa vuelven al girar.
                    if project.canAddExtraCounter {
                        AddCounterButton {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                _ = store.addExtraCounter(for: projectID)
                            }
                            Haptics.counted()
                        }
                    }

                    if isComplete {
                        ProjectDetailsCard(
                            project: project,
                            selectStatus: { status in
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.updateStatus(for: projectID, status: status)
                                }
                            },
                            commitNotes: { store.updateNotes(for: projectID, notes: $0) }
                        )
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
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

    // MARK: - Piezas de la pantalla

    /// De pie, cada pieza va en el orden guardado y se puede arrastrar: la
    /// barrita de progreso entera, el contador desde su manija.
    private func portraitBlocks(for project: StitchProject) -> some View {
        ForEach(project.blocks, id: \.self) { block in
            blockView(block, in: project)
                .onDrop(
                    of: [UTType.data],
                    delegate: BlockDropDelegate(
                        target: block,
                        dragging: $dragging,
                        move: { moved, target in
                            store.moveBlock(for: projectID, block: moved, to: target)
                        }
                    )
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
        }
    }

    @ViewBuilder
    private func blockView(_ block: ProjectBlock, in project: StitchProject) -> some View {
        switch block {
        case .counter(let counter):
            counterCard(for: counter, in: project, isDraggable: true)

        case .progress(let counter):
            if let progress = project.progress(of: counter) {
                CounterProgressChip(
                    name: project.displayName(of: counter),
                    progress: progress,
                    accentColor: StitchColors.accent(for: counter, in: project)
                )
                .contentShape(RoundedRectangle(cornerRadius: 20))
                .onTapGesture { startEditingGoal(of: counter, in: project) }
                .onDrag { beginDragging(block) }
            }
        }
    }

    /// De costado no se arrastra ni se edita: las barritas van juntas arriba,
    /// finitas, y los contadores de a dos por fila en el orden elegido.
    private func landscapeBlocks(for project: StitchProject) -> some View {
        let blocks = project.blocks
        let progressCounters = blocks.compactMap { block -> CounterID? in
            if case .progress(let counter) = block { return counter }
            return nil
        }
        let counters = blocks.compactMap { block -> CounterID? in
            if case .counter(let counter) = block { return counter }
            return nil
        }

        return VStack(spacing: 12) {
            if !progressCounters.isEmpty {
                HStack(spacing: 12) {
                    ForEach(progressCounters, id: \.self) { counter in
                        if let progress = project.progress(of: counter) {
                            CounterProgressChip(
                                name: project.displayName(of: counter),
                                progress: progress,
                                accentColor: StitchColors.accent(for: counter, in: project)
                            )
                        }
                    }
                }
            }

            VStack(spacing: 16) {
                ForEach(counters.chunked(by: 2), id: \.first) { row in
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(row, id: \.self) { counter in
                            counterCard(for: counter, in: project, isDraggable: false)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func counterCard(
        for counter: CounterID,
        in project: StitchProject,
        isDraggable: Bool
    ) -> some View {
        let name = project.displayName(of: counter)
        let block = ProjectBlock.counter(counter)

        let goalAction: (() -> Void)? = isLandscape
            ? nil
            : { startEditingGoal(of: counter, in: project) }
        let dragItem: (() -> NSItemProvider)? = isDraggable
            ? { beginDragging(block) }
            : nil

        CounterCard(
            title: rawName(of: counter, in: project),
            commitTitle: { rename(counter, to: $0) },
            defaultTitle: defaultName(of: counter),
            value: project.count(of: counter) ?? 0,
            accentColor: StitchColors.accent(for: counter, in: project),
            isCompact: isLandscape,
            hasGoal: project.goal(of: counter) != nil,
            minusAction: { adjust(counter, by: -1) },
            plusAction: { adjust(counter, by: 1) },
            resetAction: { pendingAlert = .reset(counter) },
            goalAction: goalAction,
            removeAction: removeAction(for: counter),
            dragItem: dragItem,
            dragPreviewTitle: name
        )
    }

    /// Quitar se hace de pie, con espacio para leer el aviso, y solo los
    /// contadores extra: Vueltas y Puntos son fijos.
    private func removeAction(for counter: CounterID) -> (() -> Void)? {
        guard !isLandscape, case .extra(let extraID) = counter else { return nil }
        return { pendingAlert = .remove(extraID) }
    }

    private func rawName(of counter: CounterID, in project: StitchProject) -> String {
        switch counter {
        case .rows:
            return project.rowCounterName
        case .stitches:
            return project.stitchCounterName
        case .extra(let extraID):
            return project.extraCounters.first { $0.id == extraID }?.name ?? ""
        }
    }

    private func defaultName(of counter: CounterID) -> String {
        switch counter {
        case .rows:
            return StitchProject.defaultRowCounterName
        case .stitches:
            return StitchProject.defaultStitchCounterName
        case .extra:
            return ExtraCounter.defaultName
        }
    }

    private func rename(_ counter: CounterID, to name: String) {
        switch counter {
        case .rows:
            store.updateRowCounterName(for: projectID, name: name)
        case .stitches:
            store.updateStitchCounterName(for: projectID, name: name)
        case .extra(let extraID):
            store.updateExtraCounterName(for: projectID, counterID: extraID, name: name)
        }
    }

    private func adjust(_ counter: CounterID, by amount: Int) {
        withAnimation(.easeInOut(duration: 0.18)) {
            store.adjustCount(for: projectID, counter: counter, by: amount)
        }
    }

    private func beginDragging(_ block: ProjectBlock) -> NSItemProvider {
        dragging = block
        Haptics.counted()
        // Como dato y no como texto: un campo de texto acepta texto, y soltar
        // la pieza sobre un nombre o las notas pegaría algo raro adentro.
        return NSItemProvider(
            item: Data("\(block)".utf8) as NSData,
            typeIdentifier: UTType.data.identifier
        )
    }

    // MARK: - Objetivo

    private var isEditingGoal: Binding<Bool> {
        Binding(
            get: { goalEditing != nil },
            set: { isPresented in
                if !isPresented { goalEditing = nil }
            }
        )
    }

    private var goalAlertTitle: String {
        guard let goalEditing, let project = store.project(id: projectID) else {
            return "Objetivo"
        }
        return "Objetivo de \(project.displayName(of: goalEditing).lowercased())"
    }

    private func startEditingGoal(of counter: CounterID, in project: StitchProject) {
        goalDraft = project.goal(of: counter).map(String.init) ?? ""
        goalEditing = counter
    }

    @ViewBuilder
    private func goalAlertActions(for counter: CounterID) -> some View {
        TextField("Sin objetivo", text: $goalDraft)
            .keyboardType(.numberPad)

        Button("Guardar") {
            // Vacío, cero o algo que no es un número: sin objetivo.
            saveGoal(Int(goalDraft.filter(\.isNumber)), for: counter)
        }

        if store.project(id: projectID)?.goal(of: counter) != nil {
            Button("Quitar objetivo", role: .destructive) {
                saveGoal(nil, for: counter)
            }
        }

        Button("Cancelar", role: .cancel) {}
    }

    private func saveGoal(_ goal: Int?, for counter: CounterID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            store.updateGoal(for: projectID, counter: counter, goal: goal)
        }
    }

    // MARK: - Avisos

    private func makeAlert(for alert: CounterAlert) -> Alert {
        switch alert {
        case .reset(let counter):
            let counterName = displayName(of: counter).lowercased()
            return Alert(
                title: Text("Reiniciar \(counterName)"),
                message: Text("¿Querés volver \(counterName) a cero?"),
                primaryButton: .destructive(Text("Reiniciar")) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.updateCount(for: projectID, counter: counter, count: 0)
                    }
                    Haptics.completed()
                },
                secondaryButton: .cancel(Text("Cancelar"))
            )

        case .remove(let extraID):
            let counterName = displayName(of: .extra(extraID))
            return Alert(
                title: Text("Quitar \(counterName.lowercased())"),
                message: Text("Se borra el contador y lo que llevaba contado. Podés recuperarlo con deshacer."),
                primaryButton: .destructive(Text("Quitar")) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.removeExtraCounter(for: projectID, counterID: extraID)
                    }
                    Haptics.completed()
                },
                secondaryButton: .cancel(Text("Cancelar"))
            )
        }
    }

    private func displayName(of counter: CounterID) -> String {
        store.project(id: projectID)?.displayName(of: counter) ?? defaultName(of: counter)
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
}

/// Lo que puede preguntar la pantalla antes de tocar un contador.
private enum CounterAlert: Identifiable {
    case reset(CounterID)
    case remove(ExtraCounter.ID)

    var id: String {
        switch self {
        case .reset(let counter):
            return "reset-\(counter)"
        case .remove(let extraID):
            return "remove-\(extraID)"
        }
    }
}

/// Reordena en vivo: al pasar lo arrastrado por encima de otra pieza, toma su
/// lugar. Soltar solo termina el gesto, porque el orden ya quedó guardado.
private struct BlockDropDelegate: DropDelegate {
    let target: ProjectBlock
    @Binding var dragging: ProjectBlock?
    let move: (ProjectBlock, ProjectBlock) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            move(dragging, target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        // Sin esto iOS muestra el "+" verde de copiar.
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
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
    /// Pinta la banderita llena cuando el contador ya tiene objetivo.
    var hasGoal: Bool = false
    let minusAction: () -> Void
    let plusAction: () -> Void
    let resetAction: () -> Void
    /// Abre el objetivo. `nil` esconde la banderita (de costado).
    var goalAction: (() -> Void)? = nil
    /// Solo los contadores extra se pueden quitar; Vueltas y Puntos son fijos.
    var removeAction: (() -> Void)? = nil
    /// Con esto aparece la manija para arrastrar la tarjeta a otro lugar.
    var dragItem: (() -> NSItemProvider)? = nil
    var dragPreviewTitle: String = ""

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
                // La manija va acá abajo y no en una esquina de arriba: ahí le
                // robaba ancho al nombre y cortaba los largos.
                if let dragItem {
                    DragHandle(title: dragPreviewTitle, dragItem: dragItem)
                }

                // Solo "Reiniciar": el nombre ya está arriba, y con nombres
                // largos el botón no entraba al lado de los otros.
                Button(action: resetAction) {
                    Text("Reiniciar")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(StitchColors.softTerracotta)
                        .foregroundColor(StitchColors.text)
                        .cornerRadius(18)
                }
                .accessibilityLabel("Reiniciar \(displayTitle.lowercased())")

                if let goalAction {
                    SmallCardButton(
                        systemImage: hasGoal ? "flag.fill" : "flag",
                        action: goalAction
                    )
                    .accessibilityLabel(
                        hasGoal
                            ? "Cambiar objetivo de \(displayTitle.lowercased())"
                            : "Poner objetivo a \(displayTitle.lowercased())"
                    )
                }

                if let removeAction {
                    SmallCardButton(systemImage: "trash", action: removeAction)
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

/// Botón cuadradito del pie de la tarjeta, al lado de Reiniciar.
private struct SmallCardButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(StitchColors.lavender)
                .foregroundColor(StitchColors.text)
                .cornerRadius(18)
        }
    }
}

/// La manija de la tarjeta. Se arrastra desde acá y no desde toda la tarjeta
/// para que dejar el dedo apoyado en el + no la levante sin querer. Tiene el
/// mismo fondo que los botones de al lado pero solo responde a mantener
/// apretado.
private struct DragHandle: View {
    let title: String
    let dragItem: () -> NSItemProvider

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(StitchColors.secondaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(StitchColors.background)
            .cornerRadius(18)
            .contentShape(Rectangle())
            .onDrag(dragItem) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundColor(StitchColors.text)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(StitchColors.card)
                    .clipShape(Capsule())
            }
            .accessibilityLabel("Mover \(title.lowercased())")
            .accessibilityHint("Mantené apretado y arrastrá")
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

/// La barrita de progreso de un contador: cuánto falta y qué porcentaje va
/// hecho, en poco alto. Se toca para cambiar el objetivo y se mantiene
/// apretada para llevarla a otro lugar.
private struct CounterProgressChip: View {
    let name: String
    let progress: CounterProgress
    let accentColor: Color

    private var headline: String {
        if progress.isDone {
            return "¡Listo!"
        }
        // "Falta"/"Faltan" sin el nombre del contador: el nombre se puede
        // cambiar y no hay forma segura de ponerlo en singular.
        return progress.remaining == 1 ? "Falta 1" : "Faltan \(progress.remaining)"
    }

    private var spoken: String {
        let detail = "\(name): \(progress.value) de \(progress.goal)"
        if progress.isDone {
            return "\(detail). Objetivo cumplido"
        }
        return "\(detail). \(headline), \(progress.percent) por ciento"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // Si no entra entero (de costado van varias en fila), se cae
                // el "47 de 120" antes que cortar el nombre por la mitad.
                ViewThatFits(in: .horizontal) {
                    Text("\(name) · \(progress.value) de \(progress.goal)")
                    Text(name)
                }
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(StitchColors.secondaryText)
                .lineLimit(1)

                Spacer(minLength: 6)

                Text("\(headline) · \(progress.percent) %")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(StitchColors.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }

            ProgressBar(fraction: progress.fraction, color: accentColor, height: 8)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(StitchColors.card)
        .cornerRadius(20)
        .shadow(color: StitchColors.shadow, radius: 8, x: 0, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Tocá para cambiar el objetivo")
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
