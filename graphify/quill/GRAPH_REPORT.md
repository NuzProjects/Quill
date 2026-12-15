# Graph Report - quill-src  (2026-12-15)

## Corpus Check
- 328 files · ~132,280 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 34 file(s) not represented in the graph (top: (none) 13, .plist 3, .xcworkspacedata 2)

## Summary
- 3481 nodes · 7385 edges · 224 communities (165 shown, 59 thin omitted)
- Extraction: 91% EXTRACTED · 9% INFERRED · 0% AMBIGUOUS · INFERRED: 681 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Background Tasks and Extensions
- Backup Encryption
- NimbleViews UI Kit
- Server Installer and Environment
- CI Workflows
- Grid Layout Components
- Navigation Views
- App Compatibility Checks
- Library Management
- Apple ID Crypto
- Revoke and Sign-In Flow
- Apple GrandSlam Auth
- Group 12
- Group 13
- Group 14
- Group 15
- Group 16
- Group 17
- Group 18
- Group 19
- Group 20
- Group 21
- Group 22
- Group 23
- Group 24
- Group 25
- Group 26
- Group 27
- Group 28
- Group 29
- Group 30
- Group 31
- Group 32
- Group 33
- Group 34
- Group 35
- Group 36
- Group 37
- Group 38
- Group 39
- Group 40
- Group 41
- Group 42
- Group 43
- Group 44
- Group 45
- Group 46
- Group 47
- Group 48
- Group 49
- Group 50
- Group 51
- Group 52
- Group 53
- Group 54
- Group 55
- Group 56
- Group 57
- Group 58
- Group 59
- Group 60
- Group 61
- Group 62
- Group 63
- Group 64
- Group 65
- Group 66
- Group 67
- Group 68
- Group 69
- Group 70
- Group 71
- Group 72
- Group 73
- Group 74
- Group 75
- Group 76
- Group 77
- Group 78
- Group 79
- Group 80
- Group 81
- Group 82
- Group 83
- Group 84
- Group 85
- Group 86
- Group 87
- Group 88
- Group 89
- Group 90
- Group 91
- Group 92
- Group 93
- Group 94
- Group 95
- Group 96
- Group 97
- Group 98
- Group 99
- Group 100
- Group 101
- Group 102
- Group 103
- Group 104
- Group 105
- Group 106
- Group 107
- Group 108
- Group 109
- Group 110
- Group 111
- Group 112
- Group 113
- Group 114
- Group 115
- Group 116
- Group 117
- Group 118
- Group 119
- Group 120
- Group 121
- Group 122
- Group 123
- Group 124
- Group 125
- Group 126
- Group 127
- Group 128
- Group 129
- Group 130
- Group 131
- Group 132
- Group 133
- Group 134
- Group 135
- Group 136
- Group 137
- Group 138
- Group 139
- Group 140
- Group 141
- Group 142
- Group 143
- Group 144
- Group 145
- Group 146
- Group 147
- Group 148
- Group 149
- Group 150
- Group 152
- Group 153
- Group 154
- Group 155
- Group 156
- Group 157
- Group 158
- Group 159
- Group 160
- Group 161
- Group 162
- Group 163
- Group 164
- Group 165
- Group 166
- Group 167
- Group 168
- Group 169
- Group 170
- Group 171
- Group 172
- Group 173
- Group 174
- Group 175
- Group 176
- Group 177
- Group 178
- Group 179
- Group 180
- Group 181
- Group 182
- Group 183
- Group 184
- Group 185
- Group 186
- Group 187
- Group 188
- Group 189
- Group 190
- Group 191
- Group 192
- Group 193
- Group 194
- Group 195
- Group 197
- Group 199
- Group 200
- Group 201
- Group 202
- Group 203
- Group 204
- Group 205
- Group 206
- Group 207
- Group 208
- Group 209
- Group 210
- Group 211
- Group 212
- Group 213
- Group 214
- Group 215
- Group 216
- Group 217
- Group 218
- Group 219
- Group 220
- Group 221
- Group 222

## God Nodes (most connected - your core abstractions)
1. `AppInfoPresentable` - 68 edges
2. `Image` - 66 edges
3. `NimbleViews` - 59 edges
4. `ServerInstaller` - 54 edges
5. `CertificatePair` - 50 edges
6. `Storage` - 49 edges
7. `ASRepository` - 48 edges
8. `NBSection` - 48 edges
9. `SigningView` - 44 edges
10. `Options` - 39 edges

## Surprising Connections (you probably didn't know these)
- `._apps` --references--> `ASRepository`  [INFERRED]
  Quill/Features/Sources/SourcePreviewView.swift → AltSourceKit/Sources/AltSourceKit/Models/ASRepository.swift
- `.body` --calls--> `Image`  [INFERRED]
  NimbleKit/Sources/NimbleViews/Views/NBButton.swift → Quill/Shared/Extensions/Image++.swift
- `.body` --calls--> `.content`  [INFERRED]
  Quill/Features/Library/Install/InstallProgressView.swift → NimbleKit/Sources/NimbleViews/Views/NBSheetButton.swift
- `.body` --calls--> `Image`  [INFERRED]
  NimbleKit/Sources/NimbleViews/Views/NBToolbarMenu.swift → Quill/Shared/Extensions/Image++.swift
- `.body` --calls--> `Group`  [INFERRED]
  QuillWidgets/HomeWidgets.swift → Quill/Features/WhatsNew/ReleaseNotesView.swift

## Import Cycles
- None detected.

## Communities (224 total, 59 thin omitted)

### Community 0 - "Background Tasks and Extensions"
Cohesion: 0.06
Nodes (15): .currentDownload, DownloadButtonView, .body, ClipboardImport, State, hidden, notAnIPA, offering (+7 more)

### Community 1 - "Backup Encryption"
Cohesion: 0.06
Nodes (25): BackupCrypto, Failure, damaged, .errorDescription, keyDerivation, notABackup, wrongPassword, DataTransferView (+17 more)

### Community 2 - "NimbleViews UI Kit"
Cohesion: 0.08
Nodes (4): NimbleViews, PhotosUI, SwiftUI, Zsign

### Community 3 - "Server Installer and Environment"
Cohesion: 0.07
Nodes (17): ._bundleID, ._bundleVersion, .displayImageLargeData, .displayImageLargeEndpoint, .displayImageSmallData, .displayImageSmallEndpoint, .html, .installManifest (+9 more)

### Community 4 - "CI Workflows"
Cohesion: 0.05
Nodes (42): concurrency, cancel-in-progress, group, default, description, options, type, GH_TOKEN (+34 more)

### Community 5 - "Grid Layout Components"
Cohesion: 0.07
Nodes (21): NBGrid, ._adaptiveColumns, .body, .body, AppVersionInfo, .body, ScrollView, SourceAppsDetailView (+13 more)

### Community 6 - "Navigation Views"
Cohesion: 0.08
Nodes (22): NBNavigationView, .body, .content, CertificateProviders, GetCertificateView, .body, ._providers, AboutView (+14 more)

### Community 7 - "App Compatibility Checks"
Cohesion: 0.08
Nodes (21): AppCompatibility, Issue, appIDLimitClose, appIDLimitReached, certificateExpired, certificateExpiresSoon, certificateRevoked, deviceNotInProfile (+13 more)

### Community 8 - "Library Management"
Cohesion: 0.06
Nodes (23): LibraryView, ._allVisibleSelected, ._filteredImportedApps, ._filteredSignedApps, Layout, .displayName, grid, .icon (+15 more)

### Community 9 - "Apple ID Crypto"
Cohesion: 0.11
Nodes (11): AppleIDCrypto, AppleIDCryptoError, .errorDescription, failed, BigNumber, .bytes, .isZero, SigningCertificateInfo (+3 more)

### Community 10 - "Revoke and Sign-In Flow"
Cohesion: 0.13
Nodes (12): AppIDUsage, AppleIDAccount, .knownUDID, Provisioned, UDIDSource, pairing, profile, AppleIDCodePrompt (+4 more)

### Community 11 - "Apple GrandSlam Auth"
Cohesion: 0.14
Nodes (13): GrandSlamClient, GrandSlamError, apple, badResponse, cancelled, .errorDescription, twoFactorFailed, unavailable (+5 more)

### Community 12 - "Group 12"
Cohesion: 0.09
Nodes (29): Source, feather, system, LocalizedDescribable, .localizedDescription, Options, AppAppearance, dark (+21 more)

### Community 13 - "Group 13"
Cohesion: 0.10
Nodes (10): NBFetchService, NBFetchServiceError, .errorDescription, invalidURL, networkError, noData, parsingError, AppUpdate (+2 more)

### Community 14 - "Group 14"
Cohesion: 0.11
Nodes (8): UIActivityViewController, DeveloperLogsView, .body, _ExportFile, .id, FileExportPicker, Coordinator, UIKit.UIActivityViewController

### Community 15 - "Group 15"
Cohesion: 0.13
Nodes (12): LibraryCellView, .body, ._desc, InstallProblem, .id, ._isSelected, AppInfoPresentable, FRAppIconView (+4 more)

### Community 16 - "Group 16"
Cohesion: 0.12
Nodes (14): GitHubAsset, .isIPA, GitHubRelease, .ipaAssets, GitHubRepository, .avatarURL, .id, .slug (+6 more)

### Community 17 - "Group 17"
Cohesion: 0.06
Nodes (32): concurrency, cancel-in-progress, group, env, CF_TOKEN, DOMAIN, FORCE, ZONE_ID (+24 more)

### Community 18 - "Group 18"
Cohesion: 0.08
Nodes (19): UpdatesView, .body, ._installTitle, info, QuillUpdater, .currentVersion, .installDate, .isBusy (+11 more)

### Community 19 - "Group 19"
Cohesion: 0.08
Nodes (14): NBList, NBListType, form, list, DefaultSigningOptionsView, .body, SigningDylibView, .body (+6 more)

### Community 20 - "Group 20"
Cohesion: 0.10
Nodes (5): SourceLinkedAppKind, imported, signed, Storage, .context

### Community 21 - "Group 21"
Cohesion: 0.09
Nodes (16): .body, InstallationView, .body, TunnelHeaderView, .body, TunnelPulseRing, .body, TunnelView (+8 more)

### Community 22 - "Group 22"
Cohesion: 0.15
Nodes (3): AppFileHandler, .resultUUID, FR

### Community 23 - "Group 23"
Cohesion: 0.13
Nodes (9): NBListAdaptable, .body, LibraryInfoView, .body, .body, SettingsDonationCellView, .body, EditDoneButton (+1 more)

### Community 24 - "Group 24"
Cohesion: 0.15
Nodes (8): DeveloperCertificate, DeveloperServices, DeveloperServicesError, apple, badResponse, .errorDescription, noTeam, DeveloperTeam

### Community 25 - "Group 25"
Cohesion: 0.11
Nodes (13): _button(), _close(), _content(), init(), _Lifetime, _normalizeInstallProgress(), _offerSemiLocal(), _openExternalInstallLink() (+5 more)

### Community 26 - "Group 26"
Cohesion: 0.11
Nodes (13): screenshotURLs, CertificatesAddView, .body, .saveButtonDisabled, .body, OnboardingView, .body, Page (+5 more)

### Community 27 - "Group 27"
Cohesion: 0.12
Nodes (9): Array, CommonCrypto, CryptoKit, Foundation, OpenSSL, String, .md5, Security (+1 more)

### Community 28 - "Group 28"
Cohesion: 0.10
Nodes (12): NBPillView, .body, PillPosition, .cornerRadii, first, last, middle, single (+4 more)

### Community 29 - "Group 29"
Cohesion: 0.15
Nodes (12): AnisetteError, .errorDescription, provisioningFailed, unreachable, AnisetteHeaders, .dictionary, AnisetteProvider, .deviceID (+4 more)

### Community 31 - "Group 31"
Cohesion: 0.16
Nodes (5): SigningProgress, Job, .secondsPerMegabyte, .visibleJobs, BackgroundAudioManager

### Community 32 - "Group 32"
Cohesion: 0.11
Nodes (8): CoreSpotlight, Darwin, IDeviceSwift, NimbleJSON, OSLog, UIKit, UniformTypeIdentifiers, ZsignC

### Community 33 - "Group 33"
Cohesion: 0.15
Nodes (4): DevLog, .crashes, .sessions, .systemLogURL

### Community 34 - "Group 34"
Cohesion: 0.15
Nodes (7): Foundation.NSFileManager, FileManager, FileManager, .archives, .certificates, .signed, .unsigned

### Community 35 - "Group 35"
Cohesion: 0.10
Nodes (6): .components, Version, .id, DateParsed, OSVersion, .description

### Community 36 - "Group 36"
Cohesion: 0.09
Nodes (11): NBTitleWithSubtitleView, .body, AppearanceTintColorView, AppearanceView, .body, ._tintColorBinding, FRIconCellView, .body (+3 more)

### Community 37 - "Group 37"
Cohesion: 0.14
Nodes (6): SigningView, .body, ._checkKey, ._effectiveIdentifier, ._extensionSummary, ._extensionsWillBeRemoved

### Community 38 - "Group 38"
Cohesion: 0.09
Nodes (9): NBUIVariableBlurView, .blurRadius, .filterClass, .filterType, .filterWithTypeSelector, .gradientMask, .layerClass, NBVariableBlurView (+1 more)

### Community 39 - "Group 39"
Cohesion: 0.09
Nodes (22): runs-on, steps, GITHUB_TOKEN, jobs, build, name, on, workflow_dispatch (+14 more)

### Community 40 - "Group 40"
Cohesion: 0.21
Nodes (6): NBSection, .body, ._header, AppInspectorView, .body, AppInspection

### Community 41 - "Group 41"
Cohesion: 0.26
Nodes (6): TweakInspector, Binary, _Cache, Context, Finding, .id

### Community 42 - "Group 42"
Cohesion: 0.09
Nodes (22): CodingKeys, appPermissions, beta, category, date, description, developer, downloadURL (+14 more)

### Community 43 - "Group 43"
Cohesion: 0.10
Nodes (12): ExpandableText, .body, ._rendered, .truncated, _HeightReader, .body, SourceAppsCellView, .body (+4 more)

### Community 44 - "Group 44"
Cohesion: 0.16
Nodes (8): CertificatesCellView, .body, ._subtitle, CertificatePair, .signedAppsList, ._profileIsExplicit, certificateExpired, .selectedCertificateCoversOneApp

### Community 46 - "Group 46"
Cohesion: 0.13
Nodes (16): ._sidebarExtraView, SourceAppsView, AppEntry, .id, ._navigationTitle, ._sortedApps, SortOption, `default` (+8 more)

### Community 47 - "Group 47"
Cohesion: 0.13
Nodes (9): EditableField, .id, identifier, name, .title, version, Level, error (+1 more)

### Community 48 - "Group 48"
Cohesion: 0.15
Nodes (14): TabEnum, certificates, .customizableTabs, .defaultTabs, .icon, library, settings, sources (+6 more)

### Community 49 - "Group 49"
Cohesion: 0.12
Nodes (4): _ResumeOnce, FileRequest, certificate, provision

### Community 50 - "Group 50"
Cohesion: 0.19
Nodes (7): CertificateSync, .isEnabled, .lastSync, Outcome, synced, unavailable, _Payload

### Community 51 - "Group 51"
Cohesion: 0.12
Nodes (11): ExtensionHealth, .appProfileURL, .extensionsCanRun, .hasWidgetsExtension, .isProvisioned, State, needsReinstall, ready (+3 more)

### Community 52 - "Group 52"
Cohesion: 0.18
Nodes (10): ProgressPopupImage, .body, ProgressPopupItem, ProgressPopupModifier, .currentID, ProgressPopupView, .body, PopupState (+2 more)

### Community 53 - "Group 53"
Cohesion: 0.12
Nodes (11): .body, .body, LibraryWidgetView, .accent, .apps, .body, .header, .medium (+3 more)

### Community 54 - "Group 54"
Cohesion: 0.25
Nodes (12): ASRepository, AppPermissions, Entitlement, Privacy, PrivacyDictionary, .privacyArray, .currentIconURL, Permission (+4 more)

### Community 55 - "Group 55"
Cohesion: 0.10
Nodes (19): CodingKeys, iPad, iPhone, url, CodingKeys, privacy, CodingKeys, apps (+11 more)

### Community 56 - "Group 56"
Cohesion: 0.14
Nodes (15): IFBundleFake, -platform, IFColor, -initWithCGColor, -initWithRedgreenbluealpha, IFImage, -CGImage, ISBundleIconFake (+7 more)

### Community 58 - "Group 58"
Cohesion: 0.23
Nodes (7): SourceSync, .isEnabled, .lastSync, Outcome, synced, unavailable, _Payload

### Community 59 - "Group 59"
Cohesion: 0.18
Nodes (10): EntitlementsReport, Input, Item, .id, .name, Source, appleID, customFile (+2 more)

### Community 60 - "Group 60"
Cohesion: 0.13
Nodes (7): Color, .rawValue, .toHex, String, EnvironmentValues, .nbInlineSectionHeaders, NBInlineSectionHeadersKey

### Community 61 - "Group 61"
Cohesion: 0.17
Nodes (10): CertificateStatusControl, .body, ImportIPAControl, .body, OpenQuillLinkIntent, PasteLinkControl, .body, SignLatestControl (+2 more)

### Community 62 - "Group 62"
Cohesion: 0.13
Nodes (5): AR, ARError, badArchive, .errorDescription, ARFileModel

### Community 63 - "Group 63"
Cohesion: 0.14
Nodes (5): PayloadRange, QuillCore, PayloadRangeTests, TransferFilesTests, XCTest

### Community 64 - "Group 64"
Cohesion: 0.13
Nodes (8): _explainFailure(), ArchiveHandler, InstallerStatusViewModel, .statusImage, .statusLabel, ZipCompression, .allCases, .label

### Community 65 - "Group 65"
Cohesion: 0.22
Nodes (5): FRAppIconLoader, FRIconAppearance, dark, light, FRIconCache

### Community 66 - "Group 66"
Cohesion: 0.14
Nodes (8): TabbarView, .body, ._libraryUpdateCount, ._selection, ._sidebarSelection, ._tabBarAtTop, ._tabView, TabTransition

### Community 67 - "Group 67"
Cohesion: 0.11
Nodes (17): description, label, options, placeholder, value, body, attributes, id (+9 more)

### Community 68 - "Group 68"
Cohesion: 0.11
Nodes (17): jobs, test, name, on, pull_request, push, workflow_dispatch, permissions (+9 more)

### Community 69 - "Group 69"
Cohesion: 0.18
Nodes (6): AnyApp, .id, Imported, .isSigned, Signed, .isSigned

### Community 70 - "Group 70"
Cohesion: 0.14
Nodes (12): ServerView, ServerPackModel, CodingKeys, ca, cert, info, key1, key2 (+4 more)

### Community 71 - "Group 71"
Cohesion: 0.23
Nodes (8): RemoteIPAInstaller, Failure, badInstallLink, download, .errorDescription, notALink, notAnIPA, sourceAlreadyAdded

### Community 73 - "Group 73"
Cohesion: 0.19
Nodes (4): ImportDownloadProgress, UpdateBackgroundLease, UpdateResigner, UpdateResignPlan

### Community 75 - "Group 75"
Cohesion: 0.15
Nodes (10): App, .currentAppVersion, .currentDate, .currentDescription, .currentDownloadUrl, .currentName, .currentUniqueId, .currentVersion (+2 more)

### Community 76 - "Group 76"
Cohesion: 0.13
Nodes (16): if, permissions, runs-on, timeout-minutes, concurrency, cancel-in-progress, group, if (+8 more)

### Community 77 - "Group 77"
Cohesion: 0.16
Nodes (6): Binding, View, CertificatesView, .body, ._selectedCertBinding, View

### Community 78 - "Group 78"
Cohesion: 0.13
Nodes (4): UIApplication, UIApplication, UIApplication, UIKit.UIApplication

### Community 79 - "Group 79"
Cohesion: 0.21
Nodes (3): FileImporterRepresentableView, Coordinator, UTType

### Community 80 - "Group 80"
Cohesion: 0.12
Nodes (16): ISGenerationRequest, -_decorationRecipeKeyFromType, -encodeWithCoder, -generateImage, -generateImageReturningRecordIdentifiers, -icon, -imageDescriptor, -init (+8 more)

### Community 81 - "Group 81"
Cohesion: 0.22
Nodes (6): InstallErrorExplainer, Explanation, InstallErrorExplainerTests, FriendlyError, .errorDescription, ToolError

### Community 82 - "Group 82"
Cohesion: 0.24
Nodes (3): CertificatesInfoEntitlementView, CertificateOverviewDetailView, .body

### Community 83 - "Group 83"
Cohesion: 0.15
Nodes (11): DisplayNameRulesView, .body, IdentifierRulesView, .body, ConfigurationDictAddView, .body, .saveButtonDisabled, ConfigurationDictView (+3 more)

### Community 84 - "Group 84"
Cohesion: 0.12
Nodes (16): ISBundleIcon, -_aspectRatio, -description, -encodeWithCoder, -initWithBundleURL, -initWithBundleURLfileExtension, -initWithBundleURLtype, -initWithBundleURLtypetagtagClass (+8 more)

### Community 85 - "Group 85"
Cohesion: 0.29
Nodes (5): MachO, .architectures, .arm64, .installName, Slice

### Community 86 - "Group 86"
Cohesion: 0.12
Nodes (15): CertificateWidgetView, .accent, .body, .certificate, .daysLeft, .daysLeftText, .header, .lockCircular (+7 more)

### Community 87 - "Group 87"
Cohesion: 0.13
Nodes (5): ActivityKit, QuillProgressAttributes, ContentState, QuillProgressAttributes, ContentState

### Community 88 - "Group 88"
Cohesion: 0.17
Nodes (6): BackgroundTasks, CoreData, NimbleExtensions, Nuke, UIKit.UIImpactFeedbackGenerator, UserNotifications

### Community 89 - "Group 89"
Cohesion: 0.24
Nodes (5): WidgetSnapshot, App, Certificate, WidgetSnapshotStore, .accessGroup

### Community 90 - "Group 90"
Cohesion: 0.12
Nodes (15): label, options, value, body, attributes, id, type, validations (+7 more)

### Community 91 - "Group 91"
Cohesion: 0.23
Nodes (5): UIAlertController, UIView, .firstTabBar, .body, UIKit.UIAlertController

### Community 92 - "Group 92"
Cohesion: 0.17
Nodes (7): NBToolbarMenuStyle, icon, text, NBButton, .body, NBToolbarMenu, .body

### Community 93 - "Group 93"
Cohesion: 0.14
Nodes (12): SourcesView, _AppMatch, .id, ._filteredRepositories, ._filteredSources, ._matchingApps, Sort, .icon (+4 more)

### Community 94 - "Group 94"
Cohesion: 0.20
Nodes (3): .lastUpdated, .body, SourcesViewModel

### Community 95 - "Group 95"
Cohesion: 0.23
Nodes (3): Permission, .id, AppInspector

### Community 96 - "Group 96"
Cohesion: 0.21
Nodes (10): LockScreenProgressView, .body, ProgressBar, .body, ProgressRing, .body, ProgressSymbol, .body (+2 more)

### Community 97 - "Group 97"
Cohesion: 0.19
Nodes (3): AltSourceKit, Combine, NukeUI

### Community 98 - "Group 98"
Cohesion: 0.23
Nodes (8): AppIntents, CertificateDaysLeftIntent, CheckForAppUpdatesIntent, InstallIPAFromURLIntent, .parameterSummary, QuillShortcuts, .appShortcuts, SignLatestImportIntent

### Community 99 - "Group 99"
Cohesion: 0.25
Nodes (5): WidgetSnapshot, App, Certificate, WidgetSnapshotStore, .accessGroup

### Community 101 - "Group 101"
Cohesion: 0.13
Nodes (15): CodingKeys, AppIDName, CreationDate, derEncodedProfile, DeveloperCertificates, ExpirationDate, IsXcodeManaged, Name (+7 more)

### Community 102 - "Group 102"
Cohesion: 0.21
Nodes (3): QuillApp, .body, WidgetDataWriter

### Community 103 - "Group 103"
Cohesion: 0.14
Nodes (13): label, options, value, body, attributes, id, type, validations (+5 more)

### Community 104 - "Group 104"
Cohesion: 0.14
Nodes (11): Stage, cancelled, complete, copying, failed, .fraction, .isActive, preparing (+3 more)

### Community 105 - "Group 105"
Cohesion: 0.19
Nodes (9): NBSheetButton, .backgroundColor, .body, ._cornerRadius, .foregroundColor, NSSheetButtonStyle, prominent, standard (+1 more)

### Community 106 - "Group 106"
Cohesion: 0.18
Nodes (6): LogFileView, .body, ._visible, UIUserInterfaceStyle, .allCases, .label

### Community 107 - "Group 107"
Cohesion: 0.20
Nodes (4): GitHubSourceCellView, .body, .subtitle, GitHubSources

### Community 108 - "Group 108"
Cohesion: 0.24
Nodes (3): ShareInbox, .accessGroup, Item

### Community 109 - "Group 109"
Cohesion: 0.27
Nodes (6): RemoteConfig, .cached, RemoteConfigData, Announcement, Provider, .id

### Community 110 - "Group 110"
Cohesion: 0.14
Nodes (14): AppCategory, creativity, education, entertainment, games, health, .id, .localizedDescription (+6 more)

### Community 112 - "Group 112"
Cohesion: 0.40
Nodes (12): add_source(), crashed(), import_sample_apps(), landscape_shot(), locate(), pick_device_type(), rotate(), ui-screenshots.sh script (+4 more)

### Community 113 - "Group 113"
Cohesion: 0.15
Nodes (5): Int64, .formattedByteCount, Part, SizeSlice, .id

### Community 114 - "Group 114"
Cohesion: 0.17
Nodes (8): CertificateValidityRing, .body, ._color, ._info, ._left, ._lineWidth, ._unit, ._value

### Community 116 - "Group 116"
Cohesion: 0.26
Nodes (3): ShareInbox, .accessGroup, Item

### Community 117 - "Group 117"
Cohesion: 0.17
Nodes (4): AVFoundation, UIImage, UIImage, UIKit.UIImage

### Community 119 - "Group 119"
Cohesion: 0.26
Nodes (6): NBToolbarButtonRole, cancel, close, dismiss, NBToolbarButton, .body

### Community 120 - "Group 120"
Cohesion: 0.18
Nodes (7): HideSidebarToggle, SidebarItem, allSources, github, source, tab, ._splitView

### Community 122 - "Group 122"
Cohesion: 0.24
Nodes (4): FlexibleHeaderContentModifier, FlexibleHeaderGeometry, FlexibleHeaderScrollViewModifier, View

### Community 123 - "Group 123"
Cohesion: 0.24
Nodes (7): WhatsNew, Item, .id, .shouldShow, .version, WhatsNewView, .body

### Community 124 - "Group 124"
Cohesion: 0.26
Nodes (4): CertificateFileHandler, CertificateFileHandlerError, certNotValid, .errorDescription

### Community 125 - "Group 125"
Cohesion: 0.20
Nodes (7): VPNConnector, .isEnabled, .isLocalDevVPNInstalled, VPNError, .errorDescription, notInstalled, timedOut

### Community 127 - "Group 127"
Cohesion: 0.21
Nodes (5): CertificateWidget, LibraryWidget, View, QuillWidgetsBundle, .body

### Community 128 - "Group 128"
Cohesion: 0.20
Nodes (9): entitlements, .body, Certificate, .capabilities, Capability, .deviceSummary, .isDebug, .profileType (+1 more)

### Community 129 - "Group 129"
Cohesion: 0.18
Nodes (9): Compression, extractFile(), TweakHandlerError, decompressionFailed, missingFile, noAccess, unsafeArchiveEntry, unsupportedFileExtension (+1 more)

### Community 130 - "Group 130"
Cohesion: 0.25
Nodes (11): steps, steps, steps, GH_REPO, GH_TOKEN, env, id, if (+3 more)

### Community 131 - "Group 131"
Cohesion: 0.18
Nodes (11): default, description, type, default, description, type, clear_run_history, include_transfer_helper (+3 more)

### Community 132 - "Group 132"
Cohesion: 0.18
Nodes (3): _UpdateCertificateSheet, _TopMargin, ClipboardGlassCapsule

### Community 133 - "Group 133"
Cohesion: 0.20
Nodes (10): CertificateStatus, active, .color, expired, expiringSoon, .icon, revoked, .title (+2 more)

### Community 134 - "Group 134"
Cohesion: 0.27
Nodes (5): SourceCreatorView, .body, Entry, ._includedCount, ._missingLinks

### Community 135 - "Group 135"
Cohesion: 0.38
Nodes (3): UUID, ImportProgress, Job

### Community 136 - "Group 136"
Cohesion: 0.20
Nodes (10): CodingKeys, appID, caption, date, id, imageURL, notify, tintColor (+2 more)

### Community 137 - "Group 137"
Cohesion: 0.20
Nodes (10): with, compression-level, fetch-depth, if-no-files-found, key, name, path, restore-keys (+2 more)

### Community 138 - "Group 138"
Cohesion: 0.22
Nodes (9): LSApplicationRecordFake, -appClipMetadata, -developerType, -iconResourceBundleURL, -initWithBundle, -_is_canProvideIconResources, -_IS_platformToIFPlatform, -isKindOfClass (+1 more)

### Community 139 - "Group 139"
Cohesion: 0.27
Nodes (9): -url, -makeResourceProvider, ISRecordResourceProvider, -initWithRecordoptions, -resolveResources, -setIconShape, -setResourceType, -setSuggestedRecipe (+1 more)

### Community 140 - "Group 140"
Cohesion: 0.20
Nodes (6): AppleIDSignInView, .body, ._buttonShape, ._canSignIn, ._trimmedAppleID, ._trimmedUDID

### Community 141 - "Group 141"
Cohesion: 0.36
Nodes (3): SourcesAddView, .body, .recommendedSources

### Community 142 - "Group 142"
Cohesion: 0.20
Nodes (9): SigningFileHandlerError, appNotFound, certificateFilesMissing, certificateRevoked, disinjectFailed, .errorDescription, infoPlistNotFound, missingCertifcate (+1 more)

### Community 144 - "Group 144"
Cohesion: 0.22
Nodes (7): Foundation.NSBundle, Bundle, .exec, .iconFileName, .minimumOSVersion, .name, .version

### Community 145 - "Group 145"
Cohesion: 0.33
Nodes (3): .current, SpotlightIndexer, ._indexed

### Community 147 - "Group 147"
Cohesion: 0.28
Nodes (7): InstallProgressView, .body, InstallStyleCard, .body, InstallStyleIcon, .body, .body

### Community 148 - "Group 148"
Cohesion: 0.22
Nodes (4): .certInfo, .certRevoked, CertificateExpiry, .selected

### Community 149 - "Group 149"
Cohesion: 0.42
Nodes (4): SigningExtensionsView, .body, .footer, Item

### Community 152 - "Group 152"
Cohesion: 0.25
Nodes (4): SourceAppUpdater, Failure, download, .errorDescription

### Community 153 - "Group 153"
Cohesion: 0.25
Nodes (8): CodingKeys, build, date, downloadURL, localizedDescription, minOSVersion, size, version

### Community 154 - "Group 154"
Cohesion: 0.29
Nodes (4): Foundation.NSString, LocalizedStringKey, String, .body

### Community 156 - "Group 156"
Cohesion: 0.25
Nodes (3): Foundation.NSURL, URL, URL

### Community 157 - "Group 157"
Cohesion: 0.39
Nodes (6): donePage(), escapeHTML(), isUDID(), noStore, onRequestGet(), profile()

### Community 158 - "Group 158"
Cohesion: 0.25
Nodes (7): AppleIDAccountError, certificateGone, .errorDescription, missingAccount, ImportedFileHandlerError, .errorDescription, payloadNotFound

### Community 159 - "Group 159"
Cohesion: 0.32
Nodes (3): MetricKit, CrashTrap, crashTrapSignalHandler()

### Community 160 - "Group 160"
Cohesion: 0.29
Nodes (5): Network, _GlassCapsule, OfflinePill, .body, ._pill

### Community 163 - "Group 163"
Cohesion: 0.25
Nodes (7): ReleaseError, ambiguousAsset, .errorDescription, invalidApp, invalidRepository, noIPA, requestFailed

### Community 164 - "Group 164"
Cohesion: 0.39
Nodes (3): SourcesCellView, .body, .subtitle

### Community 167 - "Group 167"
Cohesion: 0.25
Nodes (8): Kind, madeForOtherApp, missingLibrary, needsNewerIOS, nothingToInject, unreadable, wrongArchitecture, wrongPlatform

### Community 172 - "Group 172"
Cohesion: 0.33
Nodes (3): ._index, Onboarding, .shouldShow

### Community 173 - "Group 173"
Cohesion: 0.38
Nodes (4): EntitlementsReportView, .body, ._sourceIcon, ._sourceText

### Community 179 - "Group 179"
Cohesion: 0.29
Nodes (7): LinkedLibrary, .id, Kind, bundled, injected, jailbreakOnly, missing

### Community 182 - "Group 182"
Cohesion: 0.47
Nodes (3): CertificateStatusProvider, .previewValue, Value

### Community 183 - "Group 183"
Cohesion: 0.33
Nodes (5): blank_issues_enabled, contact_links, about, name, url

### Community 187 - "Group 187"
Cohesion: 0.47
Nodes (4): NIOSSL, NIOTLS, SystemConfiguration.CaptiveNetwork, Vapor

### Community 188 - "Group 188"
Cohesion: 0.33
Nodes (4): TransferFileError, .errorDescription, invalid, TransferFiles

### Community 190 - "Group 190"
Cohesion: 0.40
Nodes (3): SigningFailure, SigningFailureView, .body

### Community 192 - "Group 192"
Cohesion: 0.40
Nodes (5): if, permissions, runs-on, clear-run-history, actions

### Community 193 - "Group 193"
Cohesion: 0.40
Nodes (5): runner, default, description, options, type

### Community 200 - "Group 200"
Cohesion: 0.40
Nodes (3): QuillProgressAttributes.ContentState, .percent, .percentText

### Community 204 - "Group 204"
Cohesion: 0.83
Nodes (3): escapeXML(), isLocalPayload(), onRequestGet()

### Community 205 - "Group 205"
Cohesion: 0.50
Nodes (4): default, description, type, delete_beta_releases

### Community 206 - "Group 206"
Cohesion: 0.50
Nodes (4): keep_newest_beta, default, description, type

### Community 207 - "Group 207"
Cohesion: 0.50
Nodes (4): publish_release, default, description, type

### Community 215 - "Group 215"
Cohesion: 0.50
Nodes (3): ServerStartError, .errorDescription, unavailable

### Community 216 - "Group 216"
Cohesion: 0.67
Nodes (4): IFBundle, -iconDictionary, -initWithURL, -iconDictionary

## Knowledge Gaps
- **537 isolated node(s):** `.rawValue`, `id`, `name`, `subtitle`, `description` (+532 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 1201 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **59 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `SwiftUI` connect `NimbleViews UI Kit` to `Grid Layout Components`, `Navigation Views`, `Group 135`, `Group 14`, `Group 18`, `Group 19`, `Group 147`, `Group 21`, `Group 23`, `Group 25`, `Group 154`, `Group 155`, `Group 28`, `Group 27`, `Group 32`, `Group 160`, `Group 35`, `Group 36`, `Group 171`, `Group 172`, `Group 43`, `Group 174`, `Group 48`, `Group 52`, `Group 181`, `Group 184`, `Group 185`, `Group 186`, `Group 187`, `Group 60`, `Group 61`, `Group 190`, `Group 65`, `Group 195`, `Group 199`, `Group 201`, `Group 77`, `Group 209`, `Group 210`, `Group 211`, `Group 212`, `Group 88`, `Group 219`, `Group 92`, `Group 220`, `Group 221`, `Group 96`, `Group 97`, `Group 105`, `Group 109`, `Group 122`, `Group 123`, `Group 127`?**
  _High betweenness centrality (0.113) - this node is a cross-community bridge._
- **Are the 2 inferred relationships involving `AppInfoPresentable` (e.g. with `._iconUrl()` and `.update()`) actually correct?**
  _`AppInfoPresentable` has 2 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.rawValue`, `id`, `name` to the rest of the system?**
  _537 weakly-connected nodes found - possible missing edges._
- **Should `Background Tasks and Extensions` be split into smaller, more focused modules?**
  _Cohesion score 0.05672926447574335 - nodes in this community are weakly interconnected._
- **Why does `Foundation` connect `Group 27` to `Background Tasks and Extensions`, `Group 129`, `Server Installer and Environment`, `App Compatibility Checks`, `Revoke and Sign-In Flow`, `Apple GrandSlam Auth`, `Group 12`, `Group 13`, `Group 143`, `Group 16`, `Group 18`, `Group 148`, `Group 20`, `Group 24`, `Group 152`, `Group 155`, `Group 29`, `Group 159`, `Group 32`, `Group 161`, `Group 35`, `Group 165`, `Group 166`, `Group 41`, `Group 175`, `Group 177`, `Group 51`, `Group 180`, `Group 187`, `Group 188`, `Group 59`, `Group 62`, `Group 63`, `Group 73`, `Group 81`, `Group 87`, `Group 88`, `Group 217`, `Group 95`, `Group 97`, `Group 98`, `Group 107`, `Group 109`, `Group 113`, `Group 124`?**
  _High betweenness centrality (0.072) - this node is a cross-community bridge._
- **Are the 63 inferred relationships involving `Image` (e.g. with `.body` and `.body`) actually correct?**
  _`Image` has 63 INFERRED edges - model-reasoned connections that need verification._
- **Should `Backup Encryption` be split into smaller, more focused modules?**
  _Cohesion score 0.05827505827505827 - nodes in this community are weakly interconnected._