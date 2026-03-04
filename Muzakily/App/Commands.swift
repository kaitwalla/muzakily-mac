import SwiftUI

struct MuzakilyCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) { }

        CommandMenu("Playback") {
            Button("Play/Pause") {
                PlayerManager.shared.togglePlayPause()
            }
            .keyboardShortcut(.space, modifiers: [])

            Button("Next Track") {
                PlayerManager.shared.playNext()
            }
            .keyboardShortcut(.rightArrow, modifiers: .command)

            Button("Previous Track") {
                PlayerManager.shared.playPrevious()
            }
            .keyboardShortcut(.leftArrow, modifiers: .command)

            Divider()

            Button("Shuffle") {
                PlayerManager.shared.toggleShuffle()
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])

            Button("Repeat") {
                PlayerManager.shared.toggleRepeat()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Divider()

            Button("Volume Up") {
                PlayerManager.shared.adjustVolume(by: 0.1)
            }
            .keyboardShortcut(.upArrow, modifiers: .command)

            Button("Volume Down") {
                PlayerManager.shared.adjustVolume(by: -0.1)
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
        }

        CommandMenu("Library") {
            Button("Refresh Library") {
                NotificationCenter.default.post(name: .refreshLibrary, object: nil)
            }
            .keyboardShortcut("r", modifiers: .command)

            Divider()

            Button("Search...") {
                NotificationCenter.default.post(name: .focusSearch, object: nil)
            }
            .keyboardShortcut("f", modifiers: .command)
        }

        CommandGroup(replacing: .help) {
            Button("Error Log...") {
                NotificationCenter.default.post(name: .showErrorLog, object: nil)
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
        }
    }
}

extension Notification.Name {
    static let refreshLibrary = Notification.Name("refreshLibrary")
    static let focusSearch = Notification.Name("focusSearch")
    static let showErrorLog = Notification.Name("showErrorLog")
    static let songPlayRecorded = Notification.Name("songPlayRecorded")
}
