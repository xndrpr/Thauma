import SwiftUI
import ThaumaCore

/// ⌘Y: saved chats, newest first, fuzzy-searchable by title and content.
struct HistoryView: View {
    let model: LauncherModel

    private let rowHeight: CGFloat = 44
    private let maxHeight: CGFloat = 400

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        let results = model.historyResults
        if results.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.session.recentChats.isEmpty ? "No chats yet." : "No matching chats.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                if model.session.recentChats.isEmpty {
                    Text("Conversations are saved here automatically.")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, chat in
                            row(chat, selected: index == model.historySelection, current: chat.id == model.session.chatID)
                                .id(index)
                                .onTapGesture { model.openChat(chat.id) }
                                .contextMenu {
                                    Button("Open") { model.openChat(chat.id) }
                                    Button("Delete", role: .destructive) { model.session.deleteChat(chat.id) }
                                }
                        }
                    }
                    .padding(8)
                }
                .onChange(of: model.historySelection) { _, index in proxy.scrollTo(index) }
            }
            .frame(height: min(CGFloat(results.count) * (rowHeight + 2) + 16, maxHeight))
        }
    }

    private func row(_ chat: ChatSummary, selected: Bool, current: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: current ? "bubble.left.and.text.bubble.right.fill" : "bubble.left.and.text.bubble.right")
                .font(.system(size: 13))
                .foregroundStyle(.tertiary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.title)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                Text(detail(chat))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(Self.relative.localizedString(for: chat.updated, relativeTo: .now))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .frame(height: rowHeight)
        .background(selected ? AnyShapeStyle(.primary.opacity(0.08)) : AnyShapeStyle(.clear),
                    in: .rect(cornerRadius: 10, style: .continuous))
        .contentShape(.rect)
    }

    private func detail(_ chat: ChatSummary) -> String {
        let turns = chat.turnCount == 1 ? "1 message" : "\(chat.turnCount) messages"
        return [chat.model, turns].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Thumbnails of images attached to the next message, each removable.
struct AttachmentStrip: View {
    let model: LauncherModel

    var body: some View {
        HStack(spacing: 6) {
            ForEach(model.attachments) { item in
                if let image = NSImage(data: item.data) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 34, height: 34)
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            Button { model.removeAttachment(item.id) } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                            .offset(x: 5, y: -5)
                            .help("Remove image")
                        }
                        .transition(.scale(0.6).combined(with: .opacity))
                }
            }
        }
    }
}

/// Images sent with a prompt, shown under it in the conversation.
struct TurnImages: View {
    let images: [Data]

    var body: some View {
        if !images.isEmpty {
            HStack(spacing: 8) {
                ForEach(Array(images.enumerated()), id: \.offset) { _, data in
                    if let image = NSImage(data: data) {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxHeight: 120)
                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }
}
