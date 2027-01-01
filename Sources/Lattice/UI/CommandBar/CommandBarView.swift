// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The command bar's face: one field, one list. Every row is an icon, a name
/// in plain words, where it lives, and its shortcut, so the bar teaches the
/// faster way while being used.
struct CommandBarView: View {
    /// Where this copy is drawn: in the open island, or in the bar's window,
    /// which looks the same hanging from the island and floating.
    let presentation: CommandBarPresentation

    @ObservedObject private var service = CommandBarService.shared
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var uninstaller = AppUninstaller.shared
    @ObservedObject private var homebrew = HomebrewManager.shared
    @FocusState private var searchFocused: Bool
    @State private var showHomebrewDetails = false

    /// What lies under the bar's controls, made a handle: around the field and
    /// its symbol, along the edges and by the headings. A double-click brings
    /// the bar home. Dragging rides on AppKit's own window dragging — the
    /// same machinery a title bar uses — rather than a SwiftUI gesture, whose
    /// translation is read in a coordinate space that moves with the window
    /// and jitters under its own feet. On the island the bar is pulled off it.
    struct DragHandle: NSViewRepresentable {
        func makeNSView(context: Context) -> HandleView { HandleView() }
        func updateNSView(_ view: HandleView, context: Context) {}

        final class HandleView: NSView {
            private var moveObserver: NSObjectProtocol?
            private var saveTask: DispatchWorkItem?

            deinit {
                saveTask?.cancel()
                if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
            }

            override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

            override func mouseDown(with event: NSEvent) {
                if let window, CommandBarService.shared.presentation != .window {
                    CommandBarService.shared.pullBar(in: window)
                    return
                }
                if event.clickCount == 2 {
                    CommandBarService.shared.resetPanelPosition()
                    return
                }
                guard let window else { return }
                observeMovement(of: window)
                window.performDrag(with: event)
                scheduleSave()
            }

            private func observeMovement(of window: NSWindow) {
                saveTask?.cancel()
                if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
                moveObserver = NotificationCenter.default.addObserver(
                    forName: NSWindow.didMoveNotification,
                    object: window,
                    queue: .main
                ) { [weak self] _ in
                    self?.scheduleSave()
                }
            }

            private func scheduleSave() {
                saveTask?.cancel()
                let task = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
                    moveObserver = nil
                    saveTask = nil
                    CommandBarService.shared.finishPanelDrag()
                }
                saveTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: task)
            }
        }
    }

    private var text: CommandBarFeatureStrings { FeatureStrings.commandBar(l10n.language) }
    private var metrics: CommandBarMetrics { CommandBarMetrics(presentation) }
    /// Where the field's symbol, the rows' icons and every card start.
    private var textInset: CGFloat { metrics.inset + CommandBarMetrics.rowPadding }

    var body: some View {
        CommandBarWindowLayout { content }
            // The island has a handle of its own, as large as it is.
            .background { if presentation != .island { DragHandle().accessibilityHidden(true) } }
            .background {
                if presentation != .island {
                    CommandBarBackdrop(cornerRadius: metrics.radius)
                    // The window server leaves the glass out of its own hit
                    // test, as it does the island's, and a click beside the
                    // rows reached the window behind. A fill too faint to see
                    // keeps every click on the bar in this window.
                    RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                        .fill(Color.black.opacity(0.01))
                }
            }
            // The island cuts it to its own shape, which takes a moment to
            // fold after a list that is already gone.
            .clipShape(RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                .inset(by: presentation == .island ? -metrics.listCeiling : 0))
            // Dark like the island, wherever it is.
            .environment(\.colorScheme, .dark)
            .onAppear {
                focusSearch()
                service.barDidAppear()
            }
            .onChange(of: service.presentationID) { _, _ in focusSearch() }
            .onChange(of: service.mode) { _, _ in focusSearch() }
            // Typing as the drop still falls hurries it, so the bar shows what
            // is being typed right away.
            .onChange(of: service.query) { _, query in
                if !query.isEmpty, service.presentation == .droplet { CommandBarDroplet.shared.hurry() }
            }
    }

    private var content: some View {
        VStack(spacing: 0) {
            searchBar
            if let warning = service.uninstallWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, textInset)
                    .padding(.bottom, 12)
            }
            switch service.mode {
            case .search:
                if service.showsCategories { categoryStrip }
                if !service.rows.isEmpty {
                    // It unfolds with the bar and fades as the bar folds.
                    resultsList
                        .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.14))))
                } else if !trimmedQuery.isEmpty || service.activeCategory != nil {
                    // A category with nothing in it needs the same way out a
                    // fruitless search gets, or the panel is a room with no
                    // door in it.
                    emptyState
                }
            case .argument(let entryID):
                entryCard(entryID, hint: text.argumentHint)
            case .confirm(let entryID):
                confirmCard(entryID: entryID)
            case .uninstallReview:
                uninstallReviewCard
            case .uninstallHomebrewConfirm:
                uninstallHomebrewConfirmCard
            case .actions(let entryID):
                actionsList(entryID: entryID)
            case .naming(let entryID):
                entryCard(entryID, hint: text.argumentHint, warning: service.aliasWarning)
            case .capturingShortcut(let entryID):
                entryCard(entryID, hint: text.shortcutCaptureHint, warning: service.aliasWarning, showsShortcut: true)
            }
        }
    }

    /// Only the copy on screen asks for the keyboard: a hidden copy taking it
    /// would hand its own empty text back to the search.
    private var isShown: Bool {
        presentation == .island ? service.presentation == .island : service.presentation != .island
    }

    private func focusSearch() {
        DispatchQueue.main.async { if isShown { searchFocused = true } }
    }

    // MARK: - Field

    private var searchBar: some View {
        HStack(spacing: 10) {
            // It stands over the rows' icons, and turns into the category the
            // list is narrowed to.
            Image(systemName: service.activeCategory?.symbolName ?? "magnifyingglass")
                .font(.system(size: metrics.fieldFontSize - 2, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .allowsHitTesting(false)
            if let title = fieldToken {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.1), in: Capsule())
                    // Whole, unless it would leave no room to type.
                    .layoutPriority(1)
                    .allowsHitTesting(false)
            }
            TextField(fieldPlaceholder, text: $service.query)
                .textFieldStyle(.plain)
                .font(.system(size: metrics.fieldFontSize))
                .frame(minWidth: 130)
                .focused($searchFocused)
                .disableAutocorrection(true)
                .accessibilityLabel(text.pageTitle)
            if !service.query.isEmpty {
                fieldButton("xmark.circle.fill", label: l10n.s.urlCleanerClearButton) { service.query = "" }
            } else if service.mode == .search, !service.categoryChips.isEmpty {
                fieldButton(service.showsCategories ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease.circle",
                            label: text.sourcesTitle) { service.toggleCategories() }
            }
        }
        .padding(.horizontal, textInset)
        .frame(height: metrics.fieldHeight)
    }

    private func fieldButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    /// The row the field is being filled in for.
    private var fieldToken: String? {
        switch service.mode {
        case .naming(let entryID), .argument(let entryID): return service.entry(withID: entryID)?.title
        default: return nil
        }
    }

    private var fieldPlaceholder: String {
        if case .argument(let entryID) = service.mode,
           let range = service.entry(withID: entryID)?.numericRange {
            return String(format: text.argumentRangeFormat, range.lowerBound, range.upperBound)
        }
        if case .naming = service.mode { return text.aliasPlaceholder }
        return text.searchPlaceholder
    }

    private var trimmedQuery: String {
        service.query.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Categories

    /// One round button per kind of result, the chosen one spelled out. Esc
    /// always walks back to everything.
    private var categoryStrip: some View {
        ScrollViewReader { strip in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(service.categoryChips, id: \.self) { source in
                        categoryButton(source).id(source)
                    }
                }
                .padding(.horizontal, textInset)
            }
            .onChange(of: service.activeCategory) { _, category in
                // The arrow keys can walk past the edge of the row.
                guard let category else { return }
                withAnimation(.easeOut(duration: 0.12)) { strip.scrollTo(category) }
            }
        }
        .frame(height: CommandBarMetrics.categoriesHeight, alignment: .top)
    }

    private func categoryButton(_ source: CommandBarSource) -> some View {
        let isActive = service.activeCategory == source
        let title = service.categoryTitle(source)
        return Button {
            service.setCategory(isActive ? nil : source)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: source.symbolName)
                    .font(.system(size: 12.5, weight: .medium))
                if isActive {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(isActive ? .primary : .secondary)
            .padding(.horizontal, isActive ? 11 : 0)
            .frame(minWidth: 30)
            .frame(height: 30)
            .background(Color.primary.opacity(isActive ? 0.16 : 0.07), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Results

    private var resultsList: some View {
        let height = metrics.listHeight(answers: service.rows.map(\.isAnswer),
                                        headings: service.sectionTitles.count)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: CommandBarMetrics.rowSpacing) {
                    ForEach(Array(service.rows.enumerated()), id: \.element.id) { index, entry in
                        // Every heading lives in the list, directly above
                        // the rows it names.
                        if let heading = service.sectionTitles[index] {
                            sectionHeader(heading)
                        }
                        row(entry, index: index)
                            .id(entry.id)
                    }
                }
            }
            // Around the list, not in it: the bar is held by its edges too.
            .padding(.horizontal, metrics.inset)
            .safeAreaPadding(.bottom, CommandBarMetrics.listBottom)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: height)
            .mask {
                // A list that goes on fades out instead of ending mid-row.
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, height < metrics.listCeiling ? .black : .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 2 * CommandBarMetrics.listBottom)
                }
            }
            .onChange(of: service.selectedIndex) { _, index in
                guard service.rows.indices.contains(index) else { return }
                proxy.scrollTo(service.rows[index].id)
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, CommandBarMetrics.rowPadding)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: CommandBarMetrics.headingHeight, alignment: .bottom)
            .overlay { DragHandle().accessibilityHidden(true) }
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ entry: CommandBarEntry, index: Int) -> some View {
        let isSelected = index == service.selectedIndex
        return HStack(spacing: 10) {
            iconView(entry)
            titleView(entry)
                .layoutPriority(1)
            subtitleView(entry)
            Spacer(minLength: 8)
            if service.commandIsHeld, index < 9 {
                // Holding Command turns the list into nine numbered rows.
                keyCap("⌘\(index + 1)")
            } else {
                if let value = entry.answerValue {
                    Text(value)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else if let shortcut = service.rowShortcut(for: entry)?.displayString
                            ?? entry.shortcut?.displayString ?? entry.menuShortcut {
                    keyCap(shortcut)
                }
                if isSelected { selectedRowKeys(entry) }
            }
        }
        .padding(.horizontal, CommandBarMetrics.rowPadding)
        .frame(height: entry.isAnswer ? CommandBarMetrics.answerHeight : metrics.rowHeight)
        .background(rowHighlight(isSelected))
        .contentShape(Rectangle())
        .onTapGesture {
            // By identity, not by position: a background load can rebuild the
            // list between the click and this call.
            service.run(entry, fromClick: true)
        }
        .onHover { hovering in
            if hovering { service.selectFromHover(index) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(entry))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { service.run(entry, fromClick: true) }
    }

    private func rowHighlight(_ isSelected: Bool, tint: Color = .primary) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(tint.opacity(isSelected ? 0.12 : 0))
    }

    /// What else the selected row answers to, on the row itself: its actions,
    /// or carrying a result on into the next sum.
    @ViewBuilder
    private func selectedRowKeys(_ entry: CommandBarEntry) -> some View {
        if entry.reusableExpression != nil {
            keyButton("⇥", label: text.reuseHint) { service.completeSelection() }
        } else if service.canOpenActions {
            keyButton("⌘K", label: text.actionsTitle) { service.openActions() }
        }
    }

    private func keyButton(_ keys: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { keyCap(keys) }
            .buttonStyle(.plain)
            .help(label)
            .accessibilityLabel(label)
    }

    private func keyCap(_ keys: String) -> some View {
        Text(keys)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .frame(minWidth: 22)
            .frame(height: 20)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .fixedSize()
    }

    /// Everything the eye gets from a row, said in words: the name, where it
    /// lives, its value or shortcut, and the states that are only a colour.
    private func accessibilityLabel(_ entry: CommandBarEntry) -> String {
        var parts = [entry.title, entry.subtitle]
        if let value = entry.answerValue { parts.append(value) }
        if let shortcut = service.rowShortcut(for: entry)?.displayString
            ?? entry.shortcut?.displayString ?? entry.menuShortcut { parts.append(shortcut) }
        if entry.isActive { parts.append(text.stateOn) }
        if service.isPinned(entry) { parts.append(text.pinnedTitle) }
        switch entry.trouble {
        case .needsSetup(let feature, _): parts.append(String(format: text.needsSetupFormat, feature))
        case .needsPermission: parts.append(text.needsPermissionHint)
        case .warning(let message): parts.append(message)
        case nil: break
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The calculator's result gets the loud treatment.
    private func titleView(_ entry: CommandBarEntry) -> some View {
        let answer = Font.system(size: 19, weight: .semibold, design: .rounded)
        return Text(entry.title)
            // Tabular digits keep a sum steady while typing; in a color
            // value they leave gaps between letters and digits.
            .font(entry.isAnswer ? (entry.isColor ? answer : answer.monospacedDigit())
                    : .system(size: 13.5, weight: .medium))
            .lineLimit(1)
            .truncationMode(entry.isAnswer ? .middle : .tail)
            .help(entry.title)
    }

    @ViewBuilder
    private func subtitleView(_ entry: CommandBarEntry) -> some View {
        let trouble: String? = switch entry.trouble {
        case .needsSetup(let featureTitle, _): String(format: text.needsSetupFormat, featureTitle)
        case .needsPermission: text.needsPermissionHint
        case .warning(let message): message
        case nil: nil
        }
        // Among the apps alone, saying "App" on every row says nothing.
        let caption = trouble ?? (service.activeCategory == .apps ? "" : entry.subtitle)
        if !caption.isEmpty {
            Text(caption)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(trouble == nil ? .middle : .tail)
                .help(caption)
        }
    }

    private func iconView(_ entry: CommandBarEntry) -> some View {
        iconContent(entry)
            .frame(width: metrics.iconSize, height: metrics.iconSize)
            .background {
                // An app or file icon already has its own shape and padding,
                // so a plate behind it reads as a second frame.
                if entry.usesPlateIcon {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(entry.isActive ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.08))
                }
            }
            .overlay(alignment: .topTrailing) {
                if entry.isActive {
                    let statusColor: Color = if case .warning = entry.trouble { .orange } else { .green }
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                        .offset(x: 2, y: -2)
                }
            }
    }

    @ViewBuilder
    private func iconContent(_ entry: CommandBarEntry) -> some View {
        switch entry.icon {
        case .symbol(let name):
            LatticeSymbol(name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(entry.isActive ? Color.accentColor : Color.primary.opacity(0.85))
        case .appIcon(let path), .filePath(let path):
            Image(nsImage: CommandBarIconCache.icon(forPath: path))
                .resizable()
                .aspectRatio(contentMode: .fit)
        case .clipboardImage(let name):
            ClipboardThumbnailImage(source: .stored(name: name), contentMode: .fill)
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        case .color(let color):
            ColorSwatch(color: color, size: metrics.iconSize - 4)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text(text.noResultsTitle)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Button(text.noResultsAction) { service.goHome() }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    // MARK: - Actions

    /// Everything that can be done to the selected row, under that row and in
    /// the same list shape as the results, so there is nothing new to learn.
    private func actionsList(entryID: String) -> some View {
        VStack(alignment: .leading, spacing: CommandBarMetrics.rowSpacing) {
            sectionHeader(service.entry(withID: entryID)?.title ?? text.actionsTitle)
            ForEach(Array(service.actionRows.enumerated()), id: \.element.id) { index, action in
                let isSelected = index == service.actionIndex
                Button {
                    service.runAction(action)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: action.symbolName)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: metrics.iconSize, height: metrics.iconSize)
                        Text(action.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                    }
                    .foregroundStyle(action.isDestructive ? Color.red : Color.primary)
                    .padding(.horizontal, CommandBarMetrics.rowPadding)
                    .frame(height: metrics.rowHeight)
                    .background(rowHighlight(isSelected, tint: action.isDestructive ? .red : .primary))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { if $0 { service.selectFromHover(index) } }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, metrics.inset)
        .padding(.bottom, CommandBarMetrics.listBottom)
    }

    // MARK: - Cards

    /// The row being named, given a value or given a shortcut, and what the
    /// keys do meanwhile. A name or a combination already taken says so here.
    private func entryCard(_ entryID: String, hint: String, warning: String? = nil,
                           showsShortcut: Bool = false) -> some View {
        HStack(spacing: 10) {
            if let entry = service.entry(withID: entryID) {
                iconView(entry)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)
                    Text(warning ?? hint)
                        .font(.system(size: 11))
                        .foregroundStyle(warning == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if showsShortcut, let shortcut = service.rowShortcut(for: entry) {
                    keyCap(shortcut.displayString)
                }
            }
        }
        .padding(.horizontal, textInset)
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    private func confirmCard(entryID: String) -> some View {
        HStack(spacing: 10) {
            if let entry = service.entry(withID: entryID) {
                iconView(entry)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.confirmationPrompt ?? entry.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(text.confirmHint)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                // Someone who opened the bar with the mouse has to be able
                // to finish with the mouse.
                Button(l10n.s.uninstallerCancel) { service.stepBack() }
                    .buttonStyle(.bordered)
                Button(text.confirmButton) { service.runSelected() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .buttonBorderShape(.capsule)
        .padding(.horizontal, textInset)
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    // MARK: - Uninstall review

    /// The full leftover-files checklist, in place for `.uninstallReview` -
    /// the same categories, sizes and per-item toggles `UninstallerView`
    /// shows in Settings, just inline in the bar. Homebrew-managed apps are
    /// handled here too, not handed off to Settings: `.uninstallHomebrewConfirm`
    /// guards the extra confirmation `brew uninstall` needs, and
    /// `HomebrewOperationStatusView` renders its live progress inline.
    @ViewBuilder
    private var uninstallReviewCard: some View {
        switch uninstaller.phase {
        case .empty:
            VStack(spacing: 12) {
                Text(l10n.s.uninstallerSelectionUnavailable)
                    .foregroundStyle(.secondary)
                Button(l10n.s.uninstallerCancel) { service.stepBack() }
            }
            .padding(20)
        case .scanning:
            uninstallReviewBusy(l10n.s.uninstallerScanning)
        case .results:
            uninstallReviewChecklist
        case .removing:
            uninstallReviewBusy(l10n.s.uninstallerRemoving)
        case let .done(freed, failed):
            uninstallReviewDone(freed: freed, failed: failed)
        }
    }

    private func uninstallReviewBusy(_ message: String) -> some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if let target = uninstaller.target {
                HStack(spacing: 7) {
                    Image(nsImage: target.icon)
                        .resizable()
                        .frame(width: 18, height: 18)
                    Text(target.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private var uninstallReviewChecklist: some View {
        VStack(alignment: .leading, spacing: 8) {
            uninstallReviewHeader
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(AppUninstaller.Category.allCases, id: \.self) { category in
                        let group = uninstaller.items.filter { $0.category == category }
                        if !group.isEmpty {
                            uninstallCategoryGroup(group, category: category)
                        }
                    }
                }
                .padding(.horizontal, textInset)
            }
            .frame(maxHeight: metrics.listCeiling - 90)
            Divider().padding(.horizontal, textInset)
            uninstallHomebrewStatus
            uninstallReviewFooter
        }
        .padding(.vertical, 12)
    }

    /// Live progress for a Homebrew-managed app's removal, shown inline once
    /// confirmed - the same view the menu panel already shows in its own
    /// small floating window, so nothing here is rebuilt from scratch.
    @ViewBuilder
    private var uninstallHomebrewStatus: some View {
        if uninstaller.homebrewCheckFailed {
            UninstallerHomebrewFailureNote(onRetry: uninstaller.retryHomebrewCheck)
                .padding(.horizontal, textInset)
        } else if let package = uninstaller.selectedHomebrewPackage {
            if let status = homebrew.operationStatus,
               status.action == .uninstall,
               status.package?.id == package.id {
                HomebrewOperationStatusView(status: status,
                                            log: homebrew.log,
                                            terminalFallbackCommand: homebrew.terminalFallbackCommand,
                                            compact: true,
                                            showDetails: $showHomebrewDetails,
                                            onCancel: homebrew.cancelOperation,
                                            onClear: homebrew.clearLog,
                                            onOpenTerminal: homebrew.openTerminalFallback)
                    .padding(.horizontal, textInset)
                if let tap = homebrew.untrustedTap {
                    HomebrewTrustCard(tap: tap, compact: true)
                        .padding(.horizontal, textInset)
                }
                if let error = homebrew.errorMessage, !error.isEmpty {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, textInset)
                }
            } else {
                Label(String(format: l10n.s.uninstallerHomebrewPackageFormat, package.displayName),
                      systemImage: "shippingbox")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, textInset)
            }
            Divider().padding(.horizontal, textInset)
        }
    }

    private var uninstallReviewHeader: some View {
        HStack(spacing: 9) {
            if let target = uninstaller.target {
                Image(nsImage: target.icon)
                    .resizable()
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(target.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    Text(target.bundleID ?? target.url.path)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(Self.uninstallByteString(uninstaller.totalSize))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(l10n.s.uninstallerFoundTitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, textInset)
    }

    private func uninstallCategoryGroup(_ group: [AppUninstaller.Leftover],
                                        category: AppUninstaller.Category) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(uninstallCategoryLabel(category).uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
            ForEach(group) { item in
                uninstallReviewRow(item)
            }
        }
    }

    private func uninstallReviewRow(_ item: AppUninstaller.Leftover) -> some View {
        HStack(spacing: 7) {
            Toggle(item.name, isOn: uninstallIncludeBinding(item))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .focusable(interactions: .edit)
                .onKeyPress(.space) {
                    let included = uninstaller.items.first(where: { $0.id == item.id })?.include ?? false
                    uninstaller.setInclude(!included, for: item.id)
                    return .handled
                }
                .disabled(uninstaller.isRemoving)
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 5) {
                    if item.confidence == .related {
                        Label(l10n.s.cleanerOptionalSection, systemImage: "questionmark.circle")
                            .foregroundStyle(.orange)
                    }
                    Text(item.url.deletingLastPathComponent().path
                            .replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .font(.system(size: 10.5))
            }
            Spacer(minLength: 0)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.plain)
            .help(l10n.s.cleanerRevealInFinder)
            .accessibilityLabel(l10n.s.cleanerRevealInFinder)
            Text(Self.uninstallByteString(item.size))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 22)
    }

    private var uninstallReviewFooter: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(String(format: l10n.s.uninstallerSelectedFormat,
                            uninstaller.items.filter(\.include).count, uninstaller.items.count))
                    .font(.system(size: 11, weight: .medium))
                Text(Self.uninstallByteString(uninstaller.selectedSize))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(l10n.s.uninstallerCancel) { service.stepBack() }
                .buttonStyle(.bordered)
                .controlSize(.small)
            Button {
                service.runSelected()
            } label: {
                Label(uninstaller.selectedHomebrewPackage == nil
                      ? l10n.s.uninstallerRemove : l10n.s.homebrewUninstall,
                      systemImage: "trash")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(.red)
            .disabled(!uninstaller.canRemoveSelected
                      || (uninstaller.selectedHomebrewPackage != nil && homebrew.isBusy))
        }
        .padding(.horizontal, textInset)
    }

    private func uninstallReviewDone(freed: Int64, failed: [AppUninstaller.Leftover]) -> some View {
        VStack(spacing: 9) {
            Image(systemName: UninstallerSupport.doneSymbol(hasLeftovers: !failed.isEmpty))
                .font(.system(size: 28))
                .foregroundStyle(failed.isEmpty ? .green : .orange)
            Text(l10n.s.uninstallerDoneTitle)
                .font(.system(size: 13, weight: .bold))
            Text(String(format: l10n.s.uninstallerFreedFormat, Self.uninstallByteString(freed)))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if !failed.isEmpty {
                UninstallFailureNote(items: failed, compact: true)
                    .padding(.horizontal, textInset)
            }
            Button(l10n.s.uninstallerAnother) { service.runSelected() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private func uninstallIncludeBinding(_ item: AppUninstaller.Leftover) -> Binding<Bool> {
        Binding(
            get: { uninstaller.items.first(where: { $0.id == item.id })?.include ?? false },
            set: { uninstaller.setInclude($0, for: item.id) }
        )
    }

    private func uninstallCategoryLabel(_ category: AppUninstaller.Category) -> String {
        switch category {
        case .app: return l10n.s.uninstallerCatApp
        case .support: return l10n.s.uninstallerCatSupport
        case .caches: return l10n.s.uninstallerCatCaches
        case .preferences: return l10n.s.uninstallerCatPreferences
        case .containers: return l10n.s.uninstallerCatContainers
        case .logs: return l10n.s.uninstallerCatLogs
        case .state: return l10n.s.uninstallerCatState
        case .other: return l10n.s.uninstallerCatOther
        }
    }

    private static func uninstallByteString(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Guards a Homebrew-managed app's removal, the same extra step the
    /// Settings page and menu panel already ask for before running `brew
    /// uninstall` - styled like `confirmCard` since it is the same kind of
    /// destructive guard, just reached from the checklist instead of a row.
    private var uninstallHomebrewConfirmCard: some View {
        Group {
            if let target = uninstaller.target, let package = uninstaller.selectedHomebrewPackage {
                HStack(spacing: 12) {
                    Image(nsImage: target.icon)
                        .resizable()
                        .frame(width: metrics.iconSize, height: metrics.iconSize)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.s.homebrewConfirmUninstallTitle)
                            .font(.system(size: 13.5, weight: .medium))
                        Text(String(format: l10n.s.homebrewConfirmUninstallBodyFormat, package.displayName))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(l10n.s.uninstallerCancel) { service.stepBack() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button(l10n.s.homebrewUninstall) { service.runSelected() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(.red)
                }
                .padding(.horizontal, textInset)
                .padding(.vertical, 10)
            }
        }
    }
}

/// App and file icons resolved once and kept; NSWorkspace re-reads them from
/// disk on every call otherwise, once per row per render.
///
/// What it keeps is a small bitmap, not what the system hands over: a real
/// app icon carries every representation up to 1024 points, and a few hundred
/// of those held at full size would cost more memory than the rest of the app
/// put together. The rows draw at 28 points, so 64 pixels is already more
/// than any display needs.
enum CommandBarIconCache {
    private static let side: CGFloat = 64

    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 300
        // NSCache alone only sheds under system memory pressure, which is too
        // late; the cost ceiling keeps the whole set inside a few megabytes.
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    static func icon(forPath path: String) -> NSImage {
        if let cached = cache.object(forKey: path as NSString) { return cached }
        // The Mac's own Safari is a link, whose icon would carry an arrow.
        let full = NSWorkspace.shared.icon(forFile: (path as NSString).resolvingSymlinksInPath)
        let small = downsampled(full)
        cache.setObject(small, forKey: path as NSString, cost: Int(side * side * 4))
        return small
    }

    private static func downsampled(_ image: NSImage) -> NSImage {
        let size = NSSize(width: side, height: side)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(side),
                                         pixelsHigh: Int(side),
                                         bitsPerSample: 8,
                                         samplesPerPixel: 4,
                                         hasAlpha: true,
                                         isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0,
                                         bitsPerPixel: 0)
        else { return image }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: size),
                   from: .zero,
                   operation: .copy,
                   fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let result = NSImage(size: size)
        result.addRepresentation(rep)
        return result
    }
}
