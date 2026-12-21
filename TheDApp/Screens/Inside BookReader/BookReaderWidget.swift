//
//  BookReaderWidget.swift
//  TheDAppWidget
//
//  Shows the book being read. Tapping it opens that book straight away (TDA://book/<id>).
//  The app writes bookreader-widget.json into the App Group; this widget only reads it.
//

import WidgetKit
import SwiftUI

/// Same fields as BRFeed in the app (kept separate so no shared membership is needed).
private struct BookFeed: Codable {
    var id: String
    var title: String
    var library: String
    var kind: String
    var progress: Double
    var r: Double
    var g: Double
    var b: Double
}

private struct BookEntry: TimelineEntry {
    let date: Date
    let feed: BookFeed?
}

private struct BookProvider: TimelineProvider {
    private func load() -> BookFeed? {
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: WidgetShare.appGroup)?
            .appendingPathComponent("bookreader-widget.json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BookFeed.self, from: data)
    }

    func placeholder(in context: Context) -> BookEntry {
        BookEntry(date: Date(), feed: BookFeed(id: "", title: "Your book", library: "Library", kind: "PDF",
                                               progress: 0.4, r: 0.35, g: 0.45, b: 0.85))
    }

    func getSnapshot(in context: Context, completion: @escaping (BookEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : BookEntry(date: Date(), feed: load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BookEntry>) -> Void) {
        // The app asks for a reload whenever the book or its progress changes.
        completion(Timeline(entries: [BookEntry(date: Date(), feed: load())], policy: .never))
    }
}

private struct BookWidgetView: View {
    let entry: BookEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let feed = entry.feed {
                content(feed)
                    .widgetURL(URL(string: "TDA://book/\(feed.id)"))
            } else {
                empty.widgetURL(URL(string: "TDA://books"))
            }
        }
        .containerBackground(for: .widget) { background }
    }

    private var base: Color {
        guard let f = entry.feed else { return .indigo }
        return Color(red: f.r, green: f.g, blue: f.b)
    }

    private var background: some View {
        LinearGradient(colors: [base, base.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func content(_ feed: BookFeed) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "book.fill")
                Text("Continue reading").font(.caption.weight(.semibold))
                Spacer(minLength: 0)
                if family != .systemSmall { Text(feed.kind).font(.caption2.weight(.bold)) }
            }
            .foregroundStyle(.white.opacity(0.85))

            Spacer(minLength: 0)

            Text(feed.title)
                .font(family == .systemSmall ? .headline : .title3.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(family == .systemSmall ? 3 : 2)
            Text(feed.library)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)

            HStack(spacing: 8) {
                ProgressView(value: min(max(feed.progress, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(.white)
                Text("\(Int((min(max(feed.progress, 0), 1) * 100).rounded()))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "books.vertical.fill").font(.title2)
            Spacer(minLength: 0)
            Text("No book yet").font(.headline)
            Text("Open Book Reader and start a book.").font(.caption).opacity(0.85)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BookReaderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BookReaderWidget", provider: BookProvider()) { entry in
            BookWidgetView(entry: entry)
        }
        .configurationDisplayName("Book Reader")
        .description("Continue the book you were reading with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
