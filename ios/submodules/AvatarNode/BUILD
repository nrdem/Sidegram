load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("//build-system/bazel-utils:plist_fragment.bzl", "plist_fragment")

plist_fragment(
    name = "SidegramAvatarDecorationsBundleInfo",
    extension = "plist",
    template = "<key>CFBundleIdentifier</key><string>org.telegram.SidegramAvatarDecorations</string><key>CFBundleName</key><string>SidegramAvatarDecorations</string>",
)

apple_resource_bundle(
    name = "SidegramAvatarDecorationsBundle",
    infoplists = [":SidegramAvatarDecorationsBundleInfo"],
    resources = glob(["Resources/SidegramAvatarDecorations/*.png", "Resources/SidegramAvatarDecorations/*.apng"]),
)

swift_library(
    name = "AvatarNode",
    module_name = "AvatarNode",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    data = [":SidegramAvatarDecorationsBundle"],
    deps = [
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/Postbox",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/AnimationUI:AnimationUI",
        "//submodules/AppBundle:AppBundle",
        "//submodules/AccountContext:AccountContext",
        "//submodules/Emoji:Emoji",
        "//submodules/TinyThumbnail:TinyThumbnail",
        "//submodules/FastBlur:FastBlur",
        "//submodules/ComponentFlow",
        "//submodules/TelegramUI/Components/Stories/AvatarStoryIndicatorComponent",
        "//submodules/DirectMediaImageCache",
    ],
    visibility = [
        "//visibility:public",
    ],
)
