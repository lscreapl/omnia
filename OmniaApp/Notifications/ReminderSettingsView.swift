import SwiftUI
import UIKit
import OmniaDomain

struct ReminderSettingsView: View {
    @Environment(ScheduleModel.self) private var schedule
    @Bindable private var reminders = ReminderScheduler.shared
    @Bindable private var weather = WeatherModel.shared
    @AppStorage(LessonActivity.enabledKey) private var lessonActivity = true

    var body: some View {
        Form {
            if reminders.authorization == .denied {
                Section {
                    Button("Открыть настройки iOS", systemImage: "gear") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } footer: {
                    Text("Уведомления для Omnia выключены в настройках iOS.")
                }
            }

            Section {
                Toggle("Перед парой", isOn: $reminders.settings.lessonsEnabled)
                if reminders.settings.lessonsEnabled {
                    Picker("За сколько", selection: $reminders.settings.minutesBefore) {
                        ForEach(ReminderSettings.minuteChoices, id: \.self) { m in
                            Text(m == 0 ? "В начале" : "\(m) мин").tag(m)
                        }
                    }
                }
                Toggle("Пора выходить", isOn: $reminders.settings.departureEnabled)
                if reminders.settings.departureEnabled {
                    Stepper("Дорога: \(weather.settings.travelMinutes) мин", value: $weather.settings.travelMinutes, in: 5...180, step: 5)
                }
                Toggle("Пара на экране блокировки", isOn: $lessonActivity)
            } header: {
                Text("Пары")
            } footer: {
                Text("Учитываются переносы и отмены. «Пора выходить» приходит перед первой парой дня, с погодой. Во время пары на экране блокировки и в Dynamic Island видно аудиторию и сколько осталось до звонка.")
            }

            Section {
                Toggle("Утренняя сводка", isOn: $reminders.settings.morningEnabled)
                if reminders.settings.morningEnabled {
                    DatePicker("Время", selection: morningBinding, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Утро")
            } footer: {
                Text("В учебные дни: сколько пар и с какого времени, предметы, что сдавать и погода на день (если включён модуль «Погода»).")
            }

            Section {
                Toggle("О заданиях с датой", isOn: $reminders.settings.homeworkEnabled)
                if reminders.settings.homeworkEnabled {
                    Picker("Когда", selection: $reminders.settings.homeworkDaysBefore) {
                        Text("В день сдачи").tag(0)
                        Text("Накануне").tag(1)
                        Text("За 2 дня").tag(2)
                    }
                    DatePicker("Время", selection: timeBinding, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Задания")
            } footer: {
                if reminders.settings.homeworkEnabled {
                    Text("Об экзаменах, зачётах и контрольных напомним ещё и за неделю и за 3 дня.")
                }
            }

            if reminders.settings.isAnyEnabled && reminders.isAllowed {
                Section {
                    LabeledContent("Запланировано", value: "\(reminders.pendingCount)")
                    if let next = reminders.nextFire {
                        LabeledContent("Ближайшее", value: next.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))
                    }
                } footer: {
                    Text("iOS хранит до 64 уведомлений, поэтому планируются ближайшие. Список обновляется, когда открываешь приложение.")
                }
            }
        }
        .navigationTitle("Напоминания")
        .task { await reminders.updateAuthorization() }
        .onChange(of: lessonActivity) { LessonActivity.update() }
        .onChange(of: weather.settings.travelMinutes) { schedule.refreshWidgets() }
        .onChange(of: reminders.settings) { old, new in
            Task {
                if new.isAnyEnabled && !old.isAnyEnabled && reminders.authorization == .notDetermined {
                    await reminders.requestAuthorization()
                }
                schedule.refreshWidgets()
            }
        }
    }

    private var morningBinding: Binding<Date> {
        Binding {
            LocalDay.today().date(at: reminders.settings.morningTime) ?? Date()
        } set: { date in
            reminders.settings.morningTime = TimeOfDay(date: date)
        }
    }

    private var timeBinding: Binding<Date> {
        Binding {
            LocalDay.today().date(at: reminders.settings.homeworkTime) ?? Date()
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminders.settings.homeworkTime = TimeOfDay(hour: c.hour ?? 19, minute: c.minute ?? 0)
        }
    }
}
