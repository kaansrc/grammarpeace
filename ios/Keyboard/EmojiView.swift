import UIKit

/// Emoji grid with a category bar at the bottom.
final class EmojiView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    enum Action {
        case insert(String)
        case backspace, letters
    }

    private let onAction: (Action) -> Void
    private var sections: [EmojiCategory]
    private let layout = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var categoryButtons: [UIButton] = []
    private let bar = UIStackView()
    private var deleteTask: Task<Void, Never>?

    init(recent: [String], onAction: @escaping (Action) -> Void) {
        self.onAction = onAction
        sections = EmojiData.categories
        if !recent.isEmpty { sections.insert(EmojiCategory(name: "Recent", symbol: "clock", emoji: recent), at: 0) }
        super.init(frame: .zero)

        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        grid.backgroundColor = Theme.background
        grid.showsHorizontalScrollIndicator = false
        grid.dataSource = self
        grid.delegate = self
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        grid.hideEdgeEffects()
        addSubview(grid)

        bar.axis = .horizontal
        bar.distribution = .fillEqually
        addSubview(bar)
        buildBar()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func buildBar() {
        let letters = barButton(label: "Letters") { [weak self] in self?.onAction(.letters) }
        letters.setTitle("ABC", for: .normal)
        letters.setTitleColor(.label, for: .normal)
        letters.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        bar.addArrangedSubview(letters)

        for (index, section) in sections.enumerated() {
            let button = barButton(label: section.name) { [weak self] in self?.show(section: index) }
            button.setImage(Theme.symbol(section.symbol, size: 16), for: .normal)
            categoryButtons.append(button)
            bar.addArrangedSubview(button)
        }
        highlight(section: 0)

        let delete = barButton(label: "Delete") {}
        delete.setImage(Theme.symbol("delete.left", size: 17), for: .normal)
        delete.addAction(UIAction { [weak self] _ in self?.startDeleting() }, for: .touchDown)
        delete.addAction(UIAction { [weak self] _ in self?.stopDeleting() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        bar.addArrangedSubview(delete)
    }

    private func barButton(label: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .custom)
        button.tintColor = .label
        button.backgroundColor = Theme.background
        button.accessibilityLabel = label
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func startDeleting() {
        onAction(.backspace)
        deleteTask?.cancel()
        deleteTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            while !Task.isCancelled {
                guard let self, window != nil else { return }
                onAction(.backspace)
                try? await Task.sleep(nanoseconds: 70_000_000)
            }
        }
    }

    private func stopDeleting() {
        deleteTask?.cancel()
        deleteTask = nil
    }

    private func show(section: Int) {
        highlight(section: section)
        guard let attributes = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { return }
        let furthest = max(grid.contentSize.width - grid.bounds.width, 0)
        grid.setContentOffset(CGPoint(x: min(attributes.frame.minX - layout.sectionInset.left, furthest), y: 0), animated: false)
    }

    private func highlight(section: Int) {
        for (index, button) in categoryButtons.enumerated() { button.alpha = index == section ? 1 : 0.45 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let barHeight: CGFloat = 40
        let gridHeight = max(bounds.height - barHeight, 0)
        bar.frame = CGRect(x: 4, y: gridHeight, width: bounds.width - 8, height: barHeight)
        let frame = CGRect(x: 0, y: 0, width: bounds.width, height: gridHeight)
        guard grid.frame != frame, gridHeight > 0 else { return }
        grid.frame = frame
        // Whole rows only, a flow layout warns when an item is taller than the view.
        let rows = max((gridHeight / 44).rounded(.down), 1)
        let columns = max((bounds.width / 46).rounded(.down), 1)
        layout.itemSize = CGSize(width: ((bounds.width - 12) / columns).rounded(.down), height: (gridHeight / rows).rounded(.down))
        layout.invalidateLayout()
    }

    // MARK: Collection view

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].emoji.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: indexPath)
        (cell as? EmojiCell)?.show(sections[indexPath.section].emoji[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onAction(.insert(sections[indexPath.section].emoji[indexPath.item]))
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let point = CGPoint(x: scrollView.contentOffset.x + scrollView.bounds.width / 3, y: 10)
        if let section = grid.indexPathForItem(at: point)?.section { highlight(section: section) }
    }
}

private final class EmojiCell: UICollectionViewCell {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 29)
        label.textAlignment = .center
        contentView.addSubview(label)
        contentView.layer.cornerRadius = 8
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ emoji: String) {
        label.text = emoji
        accessibilityLabel = emoji
    }

    override var isHighlighted: Bool {
        didSet { contentView.backgroundColor = isHighlighted ? Theme.key : .clear }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = contentView.bounds
    }
}
