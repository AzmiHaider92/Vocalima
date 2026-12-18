# Install the real iPhone app from Windows

This installs the compiled SwiftUI app and WidgetKit extension. It does not use Safari or publish anything to the App Store.

## 1. Get the native package

The first native build succeeded: [build #3](https://github.com/AzmiHaider92/Vocalima/actions/runs/50099683310), using Xcode 26.6. It contains the compiled arm64 app and widget. On-device installation and shared storage still need testing with your Apple account.

Open [Build iPhone app](https://github.com/AzmiHaider92/Vocalima/actions/workflows/ios-build.yml). After a successful run, download the **Vocalima-iPhone** artifact and extract its ZIP to obtain `Vocalima.ipa`. The package must still be signed for your own Apple account by AltStore before iOS can run it. The workflow does not contain Apple credentials.

GitHub builds on a hosted Mac. You can keep editing the source from Windows; pushes that change native files create a new package. GitHub runner usage is subject to your account's included minutes and configured billing limits.

## 2. Install AltStore Classic

Follow the current [official Windows setup guide](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows): install the required Apple software and AltServer, connect your unlocked iPhone by USB, trust the computer, and use AltServer to install AltStore. Use **Classic**; AltStore PAL is a different product.

Enter your Apple credentials only in the local Apple/AltServer sign-in flow, never in this repository or a chat message. Trust your developer identity and enable Developer Mode when prompted by iOS.

## 3. Install Vocalima

Transfer `Vocalima.ipa` to Files on your iPhone using a method you normally use for files. In AltStore Classic, open **My Apps**, tap **+**, and choose that IPA. Keep the widget extension when asked about app extensions.

AltStore signs the app and extension for your Apple account. Vocalima reads the account-specific App Group identifier supplied by AltStore, so both processes can locate the same word list and settings.

## 4. Try the native features

Open Vocalima, save a word, then add the Vocalima widget from the iPhone Home Screen widget picker. Check that the saved word appears, changes to style colour reach the widget, and words stay saved after reopening the app. Apple Intelligence must be enabled and available for generated example sentences; internet is needed for dictionary lookup and Arabic translation.

Widget installation and App Group provisioning still need to be verified on your actual device. If installation or shared storage fails, keep the exact error message; do not remove the extension or assume the widget worked.

## 5. Continue development

With a free Apple account, apps expire after seven days unless refreshed. Use AltStore's refresh function while AltServer is reachable. Install subsequent builds with the same Apple account and bundle identity so updates preserve your data. Avoid deleting the app between updates.

The native UI includes Home, My Words, Quiz, Settings, light/dark appearance, and the chosen colour style, following the visual prototype. The app's build and installed behavior must be checked separately from the web preview.

References: [AltStore Windows setup](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows), [AltStore refresh and account limits](https://faq.altstore.io/altstore-classic/your-altstore), [AltStore's shared-group metadata](https://github.com/altstoreio/AltStore/blob/master/Shared/Extensions/Bundle%2BAltStore.swift).
