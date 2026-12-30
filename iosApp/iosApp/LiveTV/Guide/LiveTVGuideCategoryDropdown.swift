import SwiftUI

/// An anchored, scrollable category filter that keeps the Guide and its timeline mounted.
struct LiveTVGuideCategoryDropdown: View {
    let categories: [String]
    let selectedCategory: String?
    let select: (String?) -> Void

    @State private var query = ""

    private var visibleCategories: [String] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return categories }
        return categories.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Categories")
                    .font(.headline)
                    .foregroundStyle(Color.kyroOnSurface)
                Text("Filter the TV Guide")
                    .font(.caption)
                    .foregroundStyle(Color.kyroSecondaryText)
            }
            .padding(.horizontal, 4)

            TextField("Search categories", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .liveDirectorySearch()
                .accessibilityIdentifier("liveTVGuideCategorySearch")

            ScrollView {
                LazyVStack(spacing: 2) {
                    categoryButton("All Categories", category: nil,
                                   identifier: "liveTVGuideCategoryAll")
                    ForEach(visibleCategories, id: \.self) { category in
                        categoryButton(category, category: category,
                                       identifier: "liveTVGuideCategoryOption")
                    }
                    if visibleCategories.isEmpty {
                        ContentUnavailableView.search(text: query)
                            .padding(.vertical, 20)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.visible)
            .frame(maxHeight: 420)
            .accessibilityIdentifier("liveTVGuideCategoryOptions")
        }
        .padding(14)
        .frame(minWidth: 280, idealWidth: 340, maxWidth: 360, alignment: .leading)
        .background(LiveTVSurface.row, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityIdentifier("liveTVGuideCategoryDropdown")
    }

    private func categoryButton(_ title: String, category: String?, identifier: String) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            select(category)
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.kyroOnSurface)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LiveTVAccent.primaryText)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LiveTVAccent.primary.opacity(0.18))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(category.map { "\(identifier).\($0)" } ?? identifier)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
