import SwiftUI

struct ScreenMapView: View {
    let previews: [DeskPinViewModel.ScreenPreviewItem]
    @Binding var highlightedBundleID: String?

    var body: some View {
        VStack(spacing: 14) {
            if previews.isEmpty {
                emptyDisplayPlaceholder
            } else {
                ForEach(previews) { item in
                    displaySection(item)
                }
            }
        }
    }

    private var emptyDisplayPlaceholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "display.trianglebadge.exclamationmark")
                .font(.title3)
                .foregroundStyle(DeskPinTheme.textSecondary)
            Text("未检测到活动显示器")
                .font(.callout.weight(.medium))
                .foregroundStyle(DeskPinTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .background(
            RoundedRectangle(cornerRadius: DeskPinTheme.insetRadius, style: .continuous)
                .fill(DeskPinTheme.canvasWell)
        )
    }

    private func displaySection(_ item: DeskPinViewModel.ScreenPreviewItem) -> some View {
        let appCount = Set(item.windows.map(\.bundleID)).count
        let resText = DeskPinFormat.resolution(item.display.size)
        let aspect = max(1.35, min(2.2, item.display.size.width / max(1, item.display.size.height)))
        let highlightedIndex = item.windows.lastIndex { $0.bundleID == highlightedBundleID }
        let focusedIndex = highlightedIndex ?? (item.windows.isEmpty ? nil : item.windows.count - 1)
        let stackedCount = item.windows.count

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: item.display.isBuiltIn ? "laptopcomputer" : "display")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DeskPinTheme.textSecondary)
                Text(DeskPinFormat.localizedDisplayName(item.display))
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !item.display.isBuiltIn {
                    Text("副屏")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(DeskPinTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule(style: .continuous).fill(DeskPinTheme.surface))
                }
                Spacer(minLength: 4)
                Text("\(appCount) 应用")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appCount > 0 ? DeskPinTheme.textSecondary : DeskPinTheme.textTertiary)
                    .monospacedDigit()
                Text(resText)
                    .font(.caption)
                    .foregroundStyle(DeskPinTheme.textTertiary)
                    .monospacedDigit()
            }

            GeometryReader { geo in
                let canvasSize = geo.size
                let pad: CGFloat = 6
                let innerWidth = max(1, canvasSize.width - pad * 2)
                let innerHeight = max(1, canvasSize.height - pad * 2)
                let displayWidth = max(1, item.display.size.width)
                let displayHeight = max(1, item.display.size.height)

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(DeskPinTheme.canvasWell)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(DeskPinTheme.border, lineWidth: 1)
                        )

                    if item.windows.isEmpty {
                        Text("暂无已保存窗口")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textSecondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ForEach(Array(item.windows.enumerated()), id: \.offset) { idx, record in
                            let isHighlighted = highlightedBundleID == record.bundleID
                            let isFocusedTop = focusedIndex == idx
                            let normX = clamp(record.frame.origin.x / displayWidth, 0, 0.80)
                            let normY = clamp(record.frame.origin.y / displayHeight, 0, 0.72)
                            let normW = clamp(record.frame.width / displayWidth, 0.22, 1.0 - normX)
                            let normH = clamp(record.frame.height / displayHeight, 0.28, 1.0 - normY)

                            // Gentle deck stagger for overlapping windows so stacked apps remain visible.
                            let stackShift = CGFloat(min(idx, 3)) * 3.0
                            let boxW = max(56, innerWidth * normW - stackShift)
                            let boxH = max(24, innerHeight * normH - stackShift)
                            let boxX = pad + innerWidth * normX + stackShift * 0.5
                            let boxY = pad + innerHeight * normY + stackShift * 0.5

                            windowBlock(
                                record: record,
                                isHighlighted: isHighlighted,
                                showTitle: isFocusedTop,
                                extraStackedCount: (isFocusedTop && stackedCount > 1) ? (stackedCount - 1) : 0,
                                size: CGSize(width: boxW, height: boxH)
                            )
                            .offset(x: boxX, y: boxY)
                            .zIndex(isHighlighted ? 50 : Double(idx + 1))
                            .onHover { hovering in
                                withAnimation(.easeOut(duration: 0.14)) {
                                    if hovering {
                                        highlightedBundleID = record.bundleID
                                    } else if highlightedBundleID == record.bundleID {
                                        highlightedBundleID = nil
                                    }
                                }
                            }
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    highlightedBundleID = (highlightedBundleID == record.bundleID)
                                        ? nil
                                        : record.bundleID
                                }
                            }
                        }
                    }
                }
            }
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(height: previews.count > 1 ? 116 : 172)
        }
    }

    private func windowBlock(
        record: WindowRecord,
        isHighlighted: Bool,
        showTitle: Bool,
        extraStackedCount: Int,
        size: CGSize
    ) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHighlighted ? DeskPinTheme.actionSoft : DeskPinTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(
                            isHighlighted ? DeskPinTheme.action : DeskPinTheme.borderStrong,
                            lineWidth: isHighlighted ? 1.5 : 1
                        )
                )

            if showTitle {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(record.appName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isHighlighted ? DeskPinTheme.action : DeskPinTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if isHighlighted {
                            Circle()
                                .fill(DeskPinTheme.action)
                                .frame(width: 6, height: 6)
                        }
                    }

                    Spacer(minLength: 0)

                    if extraStackedCount > 0 {
                        HStack {
                            Spacer()
                            Text("另叠 \(extraStackedCount) 个窗口")
                                .font(.caption)
                                .foregroundStyle(isHighlighted ? DeskPinTheme.action : DeskPinTheme.textSecondary)
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isHighlighted ? DeskPinTheme.card : DeskPinTheme.surface)
                                )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func clamp(_ value: CGFloat, _ minVal: CGFloat, _ maxVal: CGFloat) -> CGFloat {
        min(max(value, minVal), maxVal)
    }
}
