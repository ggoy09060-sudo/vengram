load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Extension points of the «Calls» zone for the upstream call modules (TelegramCallsUI) that sit BELOW
# VGCallsMedia and do not see VGHooks. Owner: W3-3. The handlers live in VGCallsMedia (and, for the
# masks column of the call overlay, in W3-2's module); an empty point means upstream behaviour.
# Same pattern as //Vengram/Features/Appearance:VGAppearanceSettings (W2-4).
swift_library(
    name = "VGCallsMediaHooks",
    module_name = "VGCallsMediaHooks",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Vengram/VGCore:VGCore",
        "//Vengram/Features/CallsMedia/CallAudio:VGCallAudio",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramVoip:TelegramVoip",
        "//submodules/AccountContext:AccountContext",
    ],
    visibility = [
        "//visibility:public",
    ],
)
