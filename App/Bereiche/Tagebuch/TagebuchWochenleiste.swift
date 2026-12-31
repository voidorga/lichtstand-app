import LichtstandKit
import LichtstandUI
import SwiftUI

/// Kopf des Journals: Titel, Monat und wischbare Seiten zu sieben Tagen auf abgesetzter Fläche. Auf der laufenden steht heute in der Mitte, die Tage danach
/// sind grau. Tage mit Einträgen tragen einen goldenen Haken.
struct TagebuchWochenleiste: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleWeek: DayKey?

    private static let inset = 6.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title.padding(.horizontal, Theme.Space.l)
            weekdays.padding(.top, Theme.Space.m).padding(.bottom, 6)
            line
            weeksScroller.padding(.vertical, 6)
            line
        }
        // Reicht weit nach oben, damit die Fläche auch hinter den Leisten und beim Ziehen geschlossen bleibt.
        .background { Theme.raised.padding(.top, -1200) }
        .onAppear { visibleWeek = page(of: model.selectedDay) }
        // Um Mitternacht beginnen alle Seiten einen Tag später, die sichtbare bleibt dieselbe.
        .onChange(of: model.day) { visibleWeek = page(of: (visibleWeek ?? currentPage).adding(3)) }
        .onChange(of: model.selectedDay) { _, day in show(page(of: day)) }
    }

    private var line: some View { Theme.line.frame(height: 1) }

    private var currentPage: DayKey { page(of: model.day) }
    private func page(of day: DayKey) -> DayKey { JournalWeek.start(containing: day, today: model.day) }

    private func show(_ week: DayKey) {
        withAnimation(reduceMotion ? nil : .smooth) { visibleWeek = week }
    }

    private var title: some View {
        HStack(alignment: .top) {
            PageTitle("Journal", subtitle: TagebuchDatum.month((visibleWeek ?? page(of: model.selectedDay)).adding(3)))
            if model.selectedDay != model.day || (visibleWeek ?? currentPage) != currentPage {
                Button("Heute") {
                    model.selectedDay = model.day
                    show(currentPage)
                }
                .buttonStyle(TextButtonStyle(alignment: .trailing)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.today)
            }
        }
    }

    /// Alle Seiten beginnen mit demselben Wochentag, deshalb steht die Zeile still. Nur für das Auge, vorgelesen wird der Wochentag am Tag selbst.
    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                Text(TagebuchDatum.weekday(currentPage.adding(offset))).lineLimit(1).font(.footnote.weight(.medium)).foregroundStyle(offset == 3 ? Theme.textSoft : Theme.textFaint).minimumScaleFactor(0.5).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Self.inset).accessibilityHidden(true)
    }

    /// Erster Tag jeder wählbaren Seite.
    private var weeks: [DayKey] {
        let earliest = [model.records.keys.min(), model.data.journal.map(\.day).min(), model.selectedDay].compactMap { $0 }.min() ?? model.day
        return JournalWeek.starts(from: earliest, today: model.day)
    }

    private var daysWithEntries: Set<DayKey> {
        var days = Set(model.data.journal.map(\.day))
        for meal in model.data.meals { days.insert(DayKey(meal.date)) }
        return days
    }

    private var weeksScroller: some View {
        let marked = daysWithEntries
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(weeks, id: \.self) { start in
                    week(start, marked: marked)
                        .containerRelativeFrame(.horizontal)
                        .id(start)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $visibleWeek)
        .defaultScrollAnchor(.trailing)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func week(_ start: DayKey, marked: Set<DayKey>) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = start.adding(offset)
                TagebuchTagKnopf(day: day, today: model.day, isSelected: day == model.selectedDay, hasEntries: marked.contains(day)) {
                    model.selectedDay = day
                }
            }
        }
        .padding(.horizontal, Self.inset)
    }
}

private struct TagebuchTagKnopf: View {
    let day: DayKey, today: DayKey
    let isSelected: Bool
    let hasEntries: Bool
    let select: () -> Void

    private var isFuture: Bool { day > today }
    private var numberColor: Color { day == today ? Theme.today : isFuture ? Theme.textFaint : Theme.text }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                Text("\(day.day)").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(numberColor)
                    .lineLimit(1).minimumScaleFactor(0.5)
                mark
            }
            .opacity(isFuture ? 0.6 : 1)
            .padding(.top, 6).padding(.bottom, 7)
            .frame(width: 38)
            .background { if isSelected { Capsule().fill(Theme.cardStrong) } }
            .tapArea(maxWidth: .infinity)
        }
        .buttonStyle(.tap(.select))
        .disabled(isFuture)
        .accessibilityLabel(TagebuchDatum.long(day))
        .accessibilityValue(isFuture ? "liegt in der Zukunft" : hasEntries ? "mit Einträgen" : "ohne Einträge")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var mark: some View {
        ZStack {
            if hasEntries {
                Circle().fill(Theme.gold).overlay { Circle().strokeBorder(Theme.goldEdge, lineWidth: 1) }
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.text)
            } else if isFuture {
                Circle().fill(Theme.textFaint.opacity(0.35))
            } else {
                Circle().strokeBorder(isSelected ? Theme.textFaint.opacity(0.6) : Theme.line, lineWidth: 1)
            }
        }
        .frame(width: 25, height: 25)
    }
}
