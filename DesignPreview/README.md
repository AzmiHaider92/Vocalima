# Vocalima interactive design preview

Live private preview: https://vocalima-design-azmi.sinceregazelle2.chatgpt.site

This directory contains an HTML/CSS/JavaScript prototype for trying Vocalima's visual design on a phone or computer. It is separate from the SwiftUI app and WidgetKit extension. Once the design is agreed, apply it to the native screens.

`index.html` displays a 390 × 844 interactive phone viewport inside a device frame on desktop. It scales the frame to fit the browser window. `app.html` contains the app UI. On narrow phone screens, the entry page opens `app.html` directly so the device controls its own viewport and keyboard.

## Try it

Open the live link in Safari on your iPhone. Try adding **resilient**, **serendipity**, or **eloquent**; these have built-in examples for immediate design testing. The first launch is empty. Search, edit, delete, and switch appearance. In **Settings**, select Medium or Large and choose a app style colour from presets or the custom picker. Changes save automatically. Existing unedited demo entries migrate away while added and edited words are preserved.

For local editing, from the repository root run:

```sh
python3 -m http.server 8080 --directory DesignPreview
```

Then visit http://localhost:8080. No dependencies or build command are required.

## Scope and limits

- An iPhone-sized desktop frame and full-screen mobile layout, light/dark appearance, daily card, saved-word list, add/edit dialog, and a Settings tab with medium/large widget previews and preset/custom app style colours. The selected style applies to controls, highlights, tabs, and the widget, while the pomegranate logo is constant.
- Vocabulary, widget preferences, and theme are stored with localStorage in the current browser. This is not synchronized with the native app or other devices.
- A small curated word set fills instantly. Other lookups request Free Dictionary API and MyMemory from the browser; availability, CORS, rate limits, and dictionary coverage can affect results. Missing results can be entered manually. Browser lookup does not use Apple Foundation Models.
- Widget visuals are previews; a webpage cannot install a WidgetKit Home Screen widget.
- This prototype is a starting visual direction. It has not yet been ported to the native SwiftUI views.

## Checks performed

JavaScript syntax was checked. Browser checks covered automatic sample lookup, saving, same-day word stability, list search, deletion, widget size switching, light/dark appearance, and the 390px-wide mobile layout and form. Style and widget settings persistence across reloads and text contrast on dark/light backgrounds were checked. Executable state checks cover empty first launch, migration preserving added/edited words, defaults, and colour contrast. Run them with `node DesignPreview/check-state.cjs` from the repository root. App accent contrast for all preset colours plus white, black, and grey in both light and dark appearance is checked by the state script. Browser checks confirmed that the primary button and widget change colour together, while the image source and logo colours stay fixed. No physical iPhone Safari or native iOS test was run.
