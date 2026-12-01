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
                        .contentShape(.rect)
                        .onTapGesture { model.showImage(item.data) }
                        .help("Click to view")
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

/// Images sent with a prompt, shown under it in the conversation. Click one to view it large.
struct TurnImages: View {
    let images: [Data]
    var onOpen: (Data) -> Void = { _ in }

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
                            .contentShape(.rect)
                            .onTapGesture { onOpen(data) }
                            .help("Click to view")
                    }
                }
            }
        }
    }
}

/// A pasted or sent image shown large inside the panel. Click it (or press Esc) to close;
/// "Open in Preview" hands it to macOS Preview for zooming or saving.
struct ImagePreviewView: View {
    let model: LauncherModel
    let data: Data

    var body: some View {
        VStack(spacing: 10) {
            if let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    // Never larger than the image itself, so small images stay sharp.
                    .frame(maxWidth: image.size.width, maxHeight: min(image.size.height, 440))
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                    .onTapGesture { model.closeImage() }
                HStack(spacing: 14) {
                    Text(size(of: image))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                    Spacer()
                    Button { openInPreview() } label: {
                        Label("Open in Preview", systemImage: "arrow.up.forward.app")
                    }
                    Button { model.closeImage() } label: {
                        Label("Close", systemImage: "xmark")
                    }
                    .keyboardShortcut(.cancelAction)
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
        .padding(.top, 4)
    }

    private func size(of image: NSImage) -> String {
        guard let rep = image.representations.first else { return "" }
        let kb = Double(data.count) / 1024
        return "\(rep.pixelsWide) × \(rep.pixelsHigh) · " + (kb > 1024 ? String(format: "%.1f MB", kb / 1024) : "\(Int(kb)) KB")
    }

    /// Writes the image to a temporary file and opens it in Preview.
    private func openInPreview() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Thauma Images", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ext = imageMediaType(data) == "image/png" ? "png" : "jpg"
        let url = folder.appending(path: "Image \(Int(Date.now.timeIntervalSince1970)).\(ext)")
        guard (try? data.write(to: url)) != nil else { return }
        NSWorkspace.shared.open(url)
    }
}
