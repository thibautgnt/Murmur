import Foundation
import SwiftData
import Testing
@testable import VoiceInk

@Suite("Murmur defaults")
struct MurmurDefaultsTests {
    @Test func registeredDefaultsKeepMurmurChoices() {
        AppDefaults.registerDefaults()
        let registered = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)

        #expect(registered["SelectedLanguage"] as? String == "fr")
        #expect(registered["RecorderType"] as? String == "notch")
        #expect(registered["IsMenuBarOnly"] as? Bool == true)
        #expect(registered["ShowMenuBarIcon"] as? Bool == true)
        #expect(registered["isSystemMuteEnabled"] as? Bool == false)
    }

    @Test func pasteMethodDefaultsToDirectTyping() throws {
        let suite = "MurmurDefaultsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PasteMethod.current(in: defaults) == .directTyping)
    }
}

@Suite("Paste method in Electron apps")
struct ElectronPasteTests {
    private func makeBundle(electron: Bool) throws -> URL {
        let bundle = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("Sample.app")
        var frameworks = bundle.appendingPathComponent("Contents/Frameworks")
        if electron { frameworks.appendPathComponent("Electron Framework.framework") }
        try FileManager.default.createDirectory(at: frameworks, withIntermediateDirectories: true)
        return bundle
    }

    @Test func directTypingFallsBackToPasteInElectronApps() throws {
        let bundle = try makeBundle(electron: true)
        #expect(CursorPaster.resolvedMethod(.directTyping, forBundleAt: bundle) == .standard)
    }

    @Test func directTypingIsKeptInNativeApps() throws {
        let bundle = try makeBundle(electron: false)
        #expect(CursorPaster.resolvedMethod(.directTyping, forBundleAt: bundle) == .directTyping)
        #expect(CursorPaster.resolvedMethod(.directTyping, forBundleAt: nil) == .directTyping)
    }

    @Test(arguments: [PasteMethod.standard, .appleScript, .remoteTyping])
    func otherMethodsAreNeverChanged(_ method: PasteMethod) throws {
        let bundle = try makeBundle(electron: true)
        #expect(CursorPaster.resolvedMethod(method, forBundleAt: bundle) == method)
    }
}

@Suite("VoiceInk Refine language")
struct RefineLanguageTests {
    @Test func englishAnswerToFrenchDictationIsATranslation() {
        #expect(VoiceInkRefineService.isTranslation(
            of: "On va envoyer ça en prod sans attendre d'avocats",
            "We are going to send it to production without waiting for lawyers."))
        #expect(VoiceInkRefineService.isTranslation(of: "Vas-y installe-le.", "Install it."))
    }

    @Test func frenchWithEnglishWordsIsKept() {
        #expect(!VoiceInkRefineService.isTranslation(
            of: "euh change le skill s'il faut",
            "Change le skill s'il faut."))
        #expect(!VoiceInkRefineService.isTranslation(
            of: "on push le fix sur la branche main et on merge la PR",
            "On push le fix sur la branche main et on merge la PR."))
    }
}

@Suite("Recent transcripts in the menu bar")
struct RecentTranscriptsTests {
    @MainActor @Test func onlyTheLatestCompletedOnesAreListed() throws {
        let container = try ModelContainer(
            for: Transcription.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        for i in 0..<7 {
            let t = Transcription(text: "t\(i)", duration: 1, transcriptionStatus: .completed)
            t.timestamp = Date(timeIntervalSince1970: Double(i))
            context.insert(t)
        }
        for (text, status) in [("failed", TranscriptionStatus.failed), ("", .completed), ("pending", .pending)] {
            context.insert(Transcription(text: text, duration: 1, transcriptionStatus: status))
        }

        let listed = try context.fetch(LastTranscriptionService.recentCompleted(limit: 5))
        #expect(listed.map(\.text) == ["t6", "t5", "t4", "t3", "t2"])

        listed[0].enhancedText = "better"
        listed[1].enhancedText = ""
        #expect(listed[0].preferredHistoryText == "better" && listed[1].preferredHistoryText == "t5")
    }
}

@Suite("Notch waveform")
struct NotchWaveformTests {
    @Test func barsStayFlatInSilenceAndInsideTheNotch() {
        for index in 0..<5 {
            for time in stride(from: 0.0, to: 2.0, by: 0.05) {
                #expect(NotchIslandWaveform.barHeight(index: index, level: 0, time: time, maxHeight: 24) == 3)
                let loud = NotchIslandWaveform.barHeight(index: index, level: 1, time: time, maxHeight: 24)
                #expect(loud > 3 && loud <= 24)
            }
        }
    }
}

@Suite("Search")
struct MurmurSearchTests {
    @Test func searchNeverOffersTheHiddenProPage() {
        #expect(AppSearchIndex.results(for: "license").allSatisfy { $0.page != .license })
        #expect(!AppSearchIndex.results(for: "audio").isEmpty)
    }
}
