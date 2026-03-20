import ProjectDescription

let appName = "WalkieTalkie"
let bundleIdentifier = "com.devinramsammy.walkietalkie"

let project = Project(
    name: appName,
    targets: [
        .target(
            name: appName,
            destinations: .iOS,
            product: .app,
            bundleId: bundleIdentifier,
            deploymentTargets: .iOS("17.0"),
            infoPlist: .extendingDefault(
                with: [
                    "UILaunchStoryboardName": "LaunchScreen",
                    "NSSpeechRecognitionUsageDescription": "Speech recognition is used to transcribe what you say before sending it to your Discord webhook.",
                    "NSMicrophoneUsageDescription": "Microphone access is used while you hold the button to record speech for transcription.",
                    "UISupportedInterfaceOrientations": [
                        "UIInterfaceOrientationPortrait"
                    ],
                    "UISupportedInterfaceOrientations~ipad": [
                        "UIInterfaceOrientationPortrait"
                    ]
                ]
            ),
            sources: ["WalkieTalkie/Sources/**"],
            resources: ["WalkieTalkie/Resources/Assets.xcassets"],
            dependencies: [
                .sdk(name: "AVFoundation", type: .framework, status: .required),
                .sdk(name: "Speech", type: .framework, status: .required)
            ]
        )
    ]
)
