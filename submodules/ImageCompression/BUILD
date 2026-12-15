load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ImageCompression",
    module_name = "ImageCompression",
    srcs = glob([
        "Sources/**/*.swift",
    ]) + [
        # VENGRAM: outgoing photo size / quality / pixels (VGOutgoingImageHooks)
        "//Vengram/VGHooks:ImageCompressionHookSources",
    ],
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/MozjpegBinding:MozjpegBinding",
        # VENGRAM: hook points
        "//Vengram/VGCore:VGCore",
    ],
    visibility = [
        "//visibility:public",
    ],
)
