//
//  Sounds.swift
//  TheDApp
//
//  Created by Sangam Nayak on 14/12/26.
//


//
//  Sounds.swift
//  TheDApp
//
//  Short sounds for the same events as the vibrations, played with AudioToolbox.
//  Haptics calls these, so every place that vibrates also makes its sound.
//
//  These are iOS's built-in system sounds, so no audio files are needed. They follow the
//  phone's ringer switch (silent mode = no sound) and the volume. The user can also turn
//  them off with the speaker button on the Dashboard.
//
//  To change a sound, change its number in `ID`. Full list of ids:
//  https://github.com/TUNER88/iOSSystemSoundsLibrary
//

import Foundation
import AudioToolbox

enum Sounds {

    private enum ID {
        static let selection: SystemSoundID = 1104   // soft tock
        static let adding: SystemSoundID    = 1001   // swoosh (sent)
        static let right: SystemSoundID     = 1054   // positive beep
        static let wrong: SystemSoundID     = 1053   // negative beep
        static let completed: SystemSoundID = 1111   // confirm chime
        static let unchecked: SystemSoundID = 1112   // cancel
    }

    private static let defaultsKey = "appSoundsEnabled"

    /// On by default.
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    static func selection() { play(ID.selection) }
    static func adding()    { play(ID.adding) }
    static func right()     { play(ID.right) }
    static func wrong()     { play(ID.wrong) }
    static func completed() { play(ID.completed) }
    static func unchecked() { play(ID.unchecked) }

    private static func play(_ id: SystemSoundID) {
        guard isEnabled else { return }
        AudioServicesPlaySystemSound(id)
    }
}