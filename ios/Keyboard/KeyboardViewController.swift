import UIKit

final class KeyboardViewController: UIInputViewController, KeyboardHost, KeysViewDelegate {
    private lazy var model = KeyboardModel(host: self)
    private let keysView = KeysView()
    private lazy var toolbar = ToolbarView { [weak self] in self?.handle($0) }
    private var panelView: UIView?
    private var shownPanelVersion = 0
    private var heightConstraint: NSLayoutConstraint?

    var isPickingSuggestion: Bool { toolbar.isPickingSuggestion }

    private var isCompact: Bool { traitCollection.verticalSizeClass == .compact }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        view.addSubview(toolbar)
        view.addSubview(keysView)
        keysView.delegate = self
        keysView.calloutHost = view
        // iOS opens its own keyboard list on a long press, but only from a real control's touches.
        keysView.globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        let height = view.heightAnchor.constraint(equalToConstant: 264)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height

        // Contact names and the user's text replacements.
        requestSupplementaryLexicon { [weak self] lexicon in
            DispatchQueue.main.async { self?.model.load(lexicon) }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.start()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS holds back touches near the screen edges to look for swipes, which makes Q, A and P feel slow.
        for recognizer in view.window?.gestureRecognizers ?? [] {
            recognizer.delaysTouchesBegan = false
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        model.stop()
    }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.left, .right, .bottom] }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        render()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let toolbarHeight = KeyboardMetrics.toolbarHeight(compact: isCompact)
        let below = CGRect(x: 0, y: toolbarHeight, width: view.bounds.width, height: max(view.bounds.height - toolbarHeight, 0))
        toolbar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: toolbarHeight)
        keysView.frame = CGRect(x: 0, y: below.minY, width: below.width, height: max(below.height - 2, 0))
        panelView?.frame = below
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        model.fieldChanged()
    }

    // MARK: Drawing

    func render() {
        guard isViewLoaded else { return }

        // Follow the app when it asks for a dark keyboard.
        let style: UIUserInterfaceStyle = textDocumentProxy.keyboardAppearance == .dark ? .dark : .unspecified
        if view.overrideUserInterfaceStyle != style { view.overrideUserInterfaceStyle = style }

        let hasNumberRow = model.showsNumberRow && !isCompact
        let height = KeyboardMetrics.height(compact: isCompact, width: view.bounds.width, rows: hasNumberRow ? 5 : 4)
        if heightConstraint?.constant != height { heightConstraint?.constant = height }

        keysView.update(KeysView.State(
            options: KeyboardGeometry.Options(
                layer: model.layer,
                layout: model.layout,
                field: model.field,
                showsGlobe: needsInputModeSwitchKey,
                showsNumberRow: hasNumberRow
            ),
            isUppercase: model.shift != .off,
            isShiftLocked: model.shift == .locked,
            returnLabel: model.returnLabel,
            isCompact: isCompact
        ))
        toolbar.update(mode: toolbarMode, canUndo: model.canUndo)
        if shownPanelVersion != model.panelVersion {
            shownPanelVersion = model.panelVersion
            showPanel()
        }
    }

    private var toolbarMode: ToolbarView.Mode {
        switch model.panel {
        case .keys: return model.showsSuggestions ? .suggestions(model.suggestions.items) : .tools
        case .emoji: return .tools
        case .tone: return .panel("Change tone")
        case .translate: return .panel("Translate to")
        case .loading(let action): return .panel(action.title)
        case .result(let result): return .panel(result.action.title)
        case .message, .permission: return .panel("GrammarPeace")
        }
    }

    private func showPanel() {
        panelView?.removeFromSuperview()
        panelView = makePanel()
        keysView.isHidden = panelView != nil
        guard let panelView else { return }
        panelView.frame = keysView.frame
        view.addSubview(panelView)
    }

    private func makePanel() -> UIView? {
        let model = model
        switch model.panel {
        case .keys:
            return nil
        case .emoji:
            return EmojiView(recent: model.recentEmoji) { action in
                switch action {
                case .insert(let emoji): model.insertEmoji(emoji)
                case .backspace:
                    model.press(.backspace)
                    model.commit(.backspace)
                case .letters: model.closePanel()
                }
            }
        case .tone:
            let tones = Tone.menuTones + [.clear]
            return MenuPanel(titles: tones.map(\.displayName), columns: 3, prominentIndex: nil) { model.perform(.tone(tones[$0])) }
        case .translate:
            let languages = model.languages
            return MenuPanel(titles: languages.map(\.displayName), columns: isCompact ? 5 : 3, prominentIndex: 0) {
                model.pickLanguage(languages[$0])
            }
        case .loading(let action):
            return LoadingPanel(text: action.progressText) { model.closePanel() }
        case .result(let result):
            return ResultPanel(
                result: result,
                onRetry: { model.perform(result.action) },
                onCopy: { model.copy(result) },
                onReplace: { Task { await model.apply(result) } }
            )
        case .message(let text, let retry):
            guard let retry else {
                return MessagePanel(text: text, primary: ("OK", { model.closePanel() }))
            }
            return MessagePanel(
                text: text,
                primary: ("Try again", { model.perform(retry) }),
                secondary: ("Close", { model.closePanel() })
            )
        case .permission(let recipient, let action):
            return MessagePanel(
                title: recipient.question,
                text: "\(recipient.explanation) You can change this in the GrammarPeace app.",
                primary: ("Allow", { model.allowAI(for: action) }),
                secondary: ("Not now", { model.closePanel() })
            )
        }
    }

    // MARK: Toolbar

    private func handle(_ action: ToolbarView.Action) {
        switch action {
        case .improve where model.toolsJustCameBack, .tone where model.toolsJustCameBack, .translate where model.toolsJustCameBack:
            break
        case .fix: model.perform(.fix)
        case .undo: model.undoLastReplace()
        case .improve: model.perform(.tone(.clear))
        case .tone: model.setPanel(.tone)
        case .translate: model.setPanel(.translate)
        case .showTools: model.showTools()
        case .suggestion(let item): model.pick(item)
        case .close: model.closePanel()
        }
    }

    // MARK: Keys

    func keysView(_ view: KeysView, didPress action: KeyAction) { model.press(action) }
    func keysView(_ view: KeysView, didCommit action: KeyAction) { model.commit(action) }
    func keysView(_ view: KeysView, didPickAlternate text: String) { model.insertAlternate(text) }
    func keysView(_ view: KeysView, didRepeatDelete step: Int) { model.repeatDelete(step: step) }
    func keysView(_ view: KeysView, didChangeShift isDown: Bool) { model.shiftChanged(isDown: isDown) }
    func keysView(_ view: KeysView, didMoveCursor steps: Int) { model.moveCursor(steps) }
    func keysView(_ view: KeysView, spaceReachOver letter: String) -> CGFloat { model.spaceReach(over: letter) }
    func keysViewDidTick(_ view: KeysView) { model.tick() }
}
