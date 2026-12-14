<img align="left" src="https://github.com/flutter-it-dartnative/listen_it/blob/main/listen_it.png?raw=true" alt="listen_it logo" width="150" style="margin-left: -10px;"/>

<div align="right">
  <a href="https://www.buymeacoffee.com/escamoteur"><img src="https://cdn.buymeacoffee.com/buttons/default-orange.png" alt="Buy Me A Coffee" height="28" width="120"/></a>
  <br/>
  <a href="https://github.com/sponsors/escamoteur"><img src="https://img.shields.io/badge/Sponsor-❤-ff69b4?style=for-the-badge" alt="Sponsor" height="28" width="120"/></a>
</div>

<br clear="both"/>

# listen_it (DartNative)

`ValueListenable` operators (`map`, `where`, `select`, `debounce`, `async`, `combineLatest`, `mergeWith`, `listen`) and reactive collections (`ListNotifier`, `MapNotifier`, `SetNotifier`, `CustomValueNotifier`) for **DartNative**.

## Installation

```bash
dn pub add listen_it
```

Or in `pubspec.yaml`:

```yaml
dependencies:
  listen_it: ^7.0.0
```

## Notes

- Built on `package:dartnative/dartnative.dart`'s `Listenable`, `ValueListenable`, `ChangeNotifier`, and `ValueNotifier` so chains and reactive collections work seamlessly with DartNative's `watch_it`, `ValueListenableBuilder`, and `.watch(context)`.
- Uncaught listener exceptions in `CustomChangeNotifier` are reported via `Zone.current.handleUncaughtError` unless an `onError` callback is provided.
- Once DartNative re-exports Flutter's official `package:listen`, `listen_it` on `dartpub.dev` and `pub.dev` will converge onto the same underlying types with zero breaking change.

For full documentation, see [flutter-it.dev](https://flutter-it.dev/documentation/listen_it/listen_it).
