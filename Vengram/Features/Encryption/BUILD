load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Feature module VGEncryption, «Шифрование»: messages encrypted with a password agreed per chat (idea from
# Darkgram, rewritten: AES-256-GCM, PBKDF2-SHA512; Darkgram's DGE1 messages are still readable).
# May depend on everything below TelegramUI; never on TelegramUI or another VG<Feature> module.
swift_library(
    name = "VGEncryption",
    module_name = "VGEncryption",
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
        # VGChatListHooks (the chat list preview of encrypted messages) compile into ChatListUI.
        "//submodules/ChatListUI:ChatListUI",
    ],
    visibility = [
        "//visibility:public",
    ],
)
