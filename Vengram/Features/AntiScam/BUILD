load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Feature module VGAntiScam, «Защита от скама»: phishing links, scam phrases, risky files (from FullGram).
# May depend on everything below TelegramUI; never on TelegramUI or another VG<Feature> module.
swift_library(
    name = "VGAntiScam",
    module_name = "VGAntiScam",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Vengram/VGCore:VGCore",
        "//Vengram/VGHooks:VGHooks",
        "//Vengram/VGSettingsUI:VGSettingsUI",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/Postbox:Postbox",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/AccountContext:AccountContext",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/ContextUI:ContextUI",
        "//submodules/AppBundle:AppBundle",
        "//submodules/UndoUI:UndoUI",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
    ],
    visibility = [
        "//visibility:public",
    ],
)
