import SwiftUI
import ClearCartEngine

/// Renders an analysis: the flagged ingredients grouped by category (most severe
/// first) and the research-backed explanation paragraph. No score or grade.
struct AnalysisView: View {
    let analysis: Analysis

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if analysis.hasRisks {
                header
                ForEach(analysis.groupedByCategory, id: \.category.id) { group in
                    CategoryCard(category: group.category, ingredients: group.ingredients)
                }
                explanation
            } else {
                clearState
            }
            disclaimer
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("\(analysis.flags.count) flagged • \(analysis.ingredientsScanned) scanned")
                .font(.headline)
            Spacer()
        }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Why these were flagged").font(.headline)
            Text(analysis.paragraph)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var clearState: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                Text("No flagged ingredients").font(.headline)
            }
            Text(analysis.paragraph).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var disclaimer: some View {
        Text(analysis.disclaimer)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CategoryCard: View {
    let category: RiskCategory
    let ingredients: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: category.severity.systemImage)
                    .foregroundStyle(category.severity.color)
                Text(category.display).font(.headline)
                Spacer()
                Text(category.severity.label.uppercased())
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(category.severity.color.opacity(0.15))
                    .foregroundStyle(category.severity.color)
                    .clipShape(Capsule())
            }
            Text(ingredients.joined(separator: ", "))
                .font(.subheadline.weight(.semibold))
            Text(category.reasoning)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let source = category.sources.first {
                Text("Source: \(source)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(category.severity.color.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
