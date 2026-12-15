load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Feature module VGPlugins, «Плагины»: JavaScript plugins run with JavaScriptCore (from AstraGram).
# May depend on everything below TelegramUI; never on TelegramUI or another VG<Feature> module.
swift_library(
    name = "VGPlugins",
    module_name = "VGPlugins",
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
        "//submodules/PromptUI:PromptUI",
        "//submodules/UndoUI:UndoUI",
    ],
    linkopts = [
        "-framework",
        "JavaScriptCore",
    ],
    visibility = [
        "//visibility:public",
    ],
)
