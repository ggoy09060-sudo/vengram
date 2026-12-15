load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Aggregator of the feature modules: only `register()` calls. TelegramUI depends on it.
# Owner: W1-2; the twelve feature modules are listed once here so nobody edits it in waves 2–4.
swift_library(
    name = "VGFeatures",
    module_name = "VGFeatures",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Vengram/VGSettingsUI:VGSettingsUI",
        "//Vengram/Features/Shared:VGFeaturesShared",
        "//Vengram/Features/GhostMode:VGGhostMode",
        "//Vengram/Features/AntiDelete:VGAntiDelete",
        "//Vengram/Features/Messages:VGMessages",
        "//Vengram/Features/Appearance:VGAppearance",
        "//Vengram/Features/Interface:VGInterface",
        "//Vengram/Features/Voice:VGVoice",
        "//Vengram/Features/CameraMasks:VGCameraMasks",
        "//Vengram/Features/CallsMedia:VGCallsMedia",
        "//Vengram/Features/Security:VGSecurity",
        "//Vengram/Features/NetworkSpoof:VGNetworkSpoof",
        "//Vengram/Features/Vless:VGVless",
        "//Vengram/Features/ProfileExport:VGProfileExport",
        # W5-SG: Swiftgram-parity features
        "//Vengram/Features/Extras:VGExtras",
        # W7-RD2: «Дата регистрации»
        "//Vengram/Features/RegDate:VGRegDate",
        # Wraithgram: «Бэкап аккаунтов»
        "//Vengram/Features/SessionBackup:VGSessionBackup",
        # Darkgram (rewritten): «Шифрование»
        "//Vengram/Features/Encryption:VGEncryption",
        # AstraGram + FullGram + Darkgram: «ИИ»
        "//Vengram/Features/AI:VGAI",
        # AstraGram: «Плагины»
        "//Vengram/Features/Plugins:VGPlugins",
        # FullGram: «Защита от скама»
        "//Vengram/Features/AntiScam:VGAntiScam",
    ],
    visibility = [
        "//visibility:public",
    ],
)
