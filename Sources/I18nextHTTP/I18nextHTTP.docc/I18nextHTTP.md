# ``I18nextHTTP``

Load i18next translation bundles over HTTP, with [RequestDL](https://github.com/request-dl/request-dl-nio).

@Metadata {

    @PageColor(blue)

    @Available(macOS, introduced: "12.0")
    @Available(iOS, introduced: "15.0")
    @Available(tvOS, introduced: "15.0")
    @Available(watchOS, introduced: "9.0")
    @Available(visionOS, introduced: "1.0")
    @Available("Swift", introduced: "6.4")

    @SupportedLanguage(swift)
}

## Overview

``HTTPBackend`` is a [`Backend`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next/backend) for [`I18next`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next). The transport is fixed per platform: `URLSession` on Apple
platforms, SwiftNIO everywhere else.

```swift
let i18n = I18next { options in
    options.lng = "pt-BR"
    options.fallbackLng = ["en"]
    options.backend = try! HTTPBackend(
        baseURL: "https://cdn.example.com/app",
        loadPath: "locales/{{lng}}/{{ns}}.json",
        headers: ["X-Api-Key": key]
    )
}
await i18n.initialize()
```

Loading behaves as it does with any backend: failures don't throw, concurrent requests share a read, and transient
errors are retried.

## Topics

### Essentials

- <doc:Requests-and-Responses>
- ``HTTPBackend``

### Errors

- ``HTTPTransientError``
- ``HTTPBackendError``
- ``HTTPResponseTooLargeError``
