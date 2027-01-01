import Foundation
import Testing

/// «Hasta las…» y los textos de la cuenta atrás.
struct TimeTests {
    private let madrid: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        madrid.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    @MainActor private func next(_ time: Date, after now: Date) -> Date {
        WakeController.nextOccurrence(of: time, after: now, calendar: madrid)
    }

    @Test @MainActor func laterTodayOrTomorrow() {
        #expect(next(date(6, 10, 18), after: date(6, 10, 9)) == date(6, 10, 18))
        #expect(next(date(6, 10, 8), after: date(6, 10, 9)) == date(6, 11, 8))
    }

    /// La hora elegida puede llevar segundos: termina en el minuto exacto.
    @Test @MainActor func ignoresTheSeconds() {
        #expect(next(date(6, 10, 18, 5, 37), after: date(6, 10, 17)) == date(6, 10, 18, 5))
    }

    /// A las 23:30 el selector ya está en mañana (00:30): elegir las 23:50 es dentro de 20 minutos.
    @Test @MainActor func aTimePickedOnTomorrowsDateCanBeToday() {
        #expect(next(date(6, 11, 23, 50), after: date(6, 10, 23, 30)) == date(6, 10, 23, 50))
    }

    /// La noche del 27 al 28 de marzo tiene una hora menos, y la del 30 al 31 de octubre, una más.
    @Test @MainActor func respectsDaylightSavingChanges() {
        #expect(next(date(3, 27, 9), after: date(3, 27, 22)) == date(3, 28, 9))
        #expect(next(date(10, 30, 9), after: date(10, 30, 22)) == date(10, 31, 9))
    }

    /// «Hasta…» propone dentro de una hora, redondeada al siguiente cuarto.
    @Test @MainActor func suggestsTheNextQuarterAnHourFromNow() {
        func suggested(_ now: Date) -> Date { WakeController.suggestedEnd(after: now, calendar: madrid) }
        #expect(suggested(date(6, 10, 16, 39, 26)) == date(6, 10, 17, 45))
        #expect(suggested(date(6, 10, 16, 45)) == date(6, 10, 17, 45))
        #expect(suggested(date(6, 10, 23, 50)) == date(6, 11, 1))
    }

    @Test(arguments: [("⌃⌥⌘L", ["⌃", "⌥", "⌘", "L"]), ("⇧⌘Espacio", ["⇧", "⌘", "Espacio"]), ("F5", ["F5"])])
    func shortcutKeys(_ display: String, _ keys: [String]) {
        #expect(HotKeyCombo(keyCode: 0, modifiers: 0, display: display).keys == keys)
    }

    @Test(arguments: [(40.0, "40s"), (60, "1m"), (61, "2m"), (3540, "59m"), (3600, "1h 00m"), (7500, "2h 05m")])
    func compact(_ seconds: TimeInterval, _ text: String) {
        #expect(Format.compact(seconds) == text)
    }
}
