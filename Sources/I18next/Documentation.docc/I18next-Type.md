# ``I18next/I18next``

## Topics

### Creating an instance

- ``init(_:)``
- ``init(configure:)``
- ``Options``
- ``options``
- ``SaveMissingTo``
- ``initialize()``

### Translating

- ``t(_:_:)-(String,_)``
- ``t(_:_:)-([String],_)``
- ``object(_:_:)``
- ``details(_:_:)``
- ``exists(_:_:)``
- ``getFixedT(lng:ns:keyPrefix:lngs:)``
- ``FixedT``

### Languages

- ``language``
- ``languages``
- ``resolvedLanguage``
- ``changeLanguage(_:)``
- ``setLanguage(_:)``
- ``dir(_:)``
- ``languageUtils``

### Resources and loading

- ``store``
- ``loadNamespaces(_:)``
- ``loadLanguages(_:)``
- ``reloadResources(languages:namespaces:)``
- ``hasLoadedNamespace(_:lng:)``
- ``defaultNamespaces``
- ``setDefaultNamespace(_:)-(String)``
- ``setDefaultNamespace(_:)-([String])``
- ``addResourceBundle(lng:ns:resources:deep:overwrite:)``
- ``hasResourceBundle(lng:ns:)``
- ``getDataByLanguage(lng:)``
- ``hydrate(_:lng:)``
- ``cloneInstance(forkResourceStore:_:)``
- ``isClone``

### Events

- ``events``

### Formats, post-processors and handlers

- ``addFormat(_:_:)``
- ``addPostProcessor(_:_:)``
- ``Format``
- ``FormatContext``
- ``PostProcessor``
- ``PostProcessContext``
- ``MessageContext``
- ``MissingInterpolation``
- ``MissingInterpolationHandler``
- ``ReturnedObjectHandler``
