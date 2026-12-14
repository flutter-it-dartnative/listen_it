import 'package:listen_it/listen_it.dart';
import 'package:listen_it/src/functional_value_notifiers.dart';
import 'package:test/test.dart';

/// Chain Lifecycle Tests
///
/// These tests verify critical behaviors of FunctionalValueNotifier chains:
///
/// ## Key Findings:
///
/// 1. **Constructors are called only once**
///    - Chain objects are created when the expression is evaluated
///    - They are NOT recreated on each event
///    - Same objects process all events throughout their lifetime
///
/// 2. **Chains attach eagerly and detach automatically**
///    - Operators subscribe to their source in the constructor (unless
///      `lazy: true`), BEFORE any listener is added
///    - When the last listener is removed, the chain detaches from its source
///      so it never leaks a listener on the source while unobserved
///    - While detached `.value` is derived from the current source value on
///      read, so it is never stale
///
/// 3. **Resubscription works correctly**
///    - You can remove all listeners and add new ones later
///    - On re-attach the chain re-subscribes to the source AND resyncs its
///      stored value to the current source value
///
/// 4. **Memory management considerations**
///    - A chain that has listeners keeps processing events; once its last
///      listener leaves it releases the source automatically
///    - dispose() is still available to tear a chain down explicitly
///    - Variable assignment vs immediate .listen() creates different chain objects
///    - But both behave identically in terms of lifecycle
///
/// 5. **ValueListenableBuilder integration**
///    - Works seamlessly with chain objects
///    - Chain identity remains stable across rebuilds
///    - Multiple builders can share the same chain
///    - Filtering operators correctly prevent unnecessary rebuilds
///
/// ## Architecture Notes:
///
/// Chains attach to their source on creation (or on the first listener when
/// lazy) and detach on the last listener, mirroring how a widget subscribes
/// only while mounted. Re-attaching resyncs the derived value from the
/// source, and `.value` is derived on read while detached, so no listener is
/// leaked on the source while the chain is unobserved and `.value` stays
/// correct (see https://github.com/escamoteur/functional_listener/issues/13).

// Test subclasses that track constructor and handler calls
class TrackedMapValueNotifier<TIn, TOut> extends MapValueNotifier<TIn, TOut> {
  static int constructorCallCount = 0;
  int handlerCallCount = 0;

  TrackedMapValueNotifier(
    super.initialValue,
    super.previousInChain,
    super.transformation,
  ) {
    constructorCallCount++;
  }

  @override
  void init(ValueListenable<TIn> previousInChain) {
    internalHandler = () {
      handlerCallCount++;
      value = transformation(previousInChain.value);
    };
    setupChain();
  }

  static void resetCounters() {
    constructorCallCount = 0;
  }
}

class TrackedWhereValueNotifier<T> extends WhereValueNotifier<T> {
  static int constructorCallCount = 0;
  int handlerCallCount = 0;

  TrackedWhereValueNotifier(
    super.initialValue,
    super.previousInChain,
    super.selector,
  ) {
    constructorCallCount++;
  }

  @override
  void init(ValueListenable<T> previousInChain) {
    internalHandler = () {
      handlerCallCount++;
      if (selector(previousInChain.value)) {
        value = previousInChain.value;
      }
    };
    setupChain();
  }

  static void resetCounters() {
    constructorCallCount = 0;
  }
}

class TrackedSelectValueNotifier<TIn, TOut>
    extends SelectValueNotifier<TIn, TOut> {
  static int constructorCallCount = 0;
  int handlerCallCount = 0;

  TrackedSelectValueNotifier(
    super.initialValue,
    super.previousInChain,
    super.selector,
  ) {
    constructorCallCount++;
  }

  @override
  void init(ValueListenable<TIn> previousInChain) {
    internalHandler = () {
      handlerCallCount++;
      final selected = selector(previousInChain.value);
      if (selected != value) {
        value = selected;
      }
    };
    setupChain();
  }

  static void resetCounters() {
    constructorCallCount = 0;
  }
}

// A ValueNotifier that exposes whether it currently has any listeners, so tests
// can assert that derived chains attach/detach from their source correctly.
class _ObservableSource extends ValueNotifier<int> {
  _ObservableSource(super.value);
  bool get hasAnyListeners => hasListeners;
}

// Test controller class that holds chains
class TestController {
  final ValueNotifier<int> source;
  late final ValueListenable<String> chain;
  bool _disposed = false;

  TestController(this.source) {
    chain = source.where((x) => x.isEven).map((x) => 'Value: $x');
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (chain is FunctionalValueNotifier) {
      (chain as FunctionalValueNotifier).dispose();
    }
  }
}

void main() {
  group('Constructor Call Counting Tests', () {
    setUp(() {
      TrackedMapValueNotifier.resetCounters();
      TrackedWhereValueNotifier.resetCounters();
      TrackedSelectValueNotifier.resetCounters();
    });

    test('constructors are called only once when building chain', () {
      final source = ValueNotifier<int>(0);

      // Build chain manually with tracked notifiers
      final whereNotifier = TrackedWhereValueNotifier(
        source.value,
        source,
        (x) => x.isEven,
      );
      final mapNotifier = TrackedMapValueNotifier(
        'Value: ${whereNotifier.value}',
        whereNotifier,
        (x) => 'Value: $x',
      );
      final selectNotifier = TrackedSelectValueNotifier(
        mapNotifier.value.length,
        mapNotifier,
        (s) => s.length,
      );

      // Verify constructors called exactly once
      expect(TrackedWhereValueNotifier.constructorCallCount, 1);
      expect(TrackedMapValueNotifier.constructorCallCount, 1);
      expect(TrackedSelectValueNotifier.constructorCallCount, 1);

      // Add a listener
      selectNotifier.addListener(() {});

      // Constructor counts should remain the same
      expect(TrackedWhereValueNotifier.constructorCallCount, 1);
      expect(TrackedMapValueNotifier.constructorCallCount, 1);
      expect(TrackedSelectValueNotifier.constructorCallCount, 1);

      // Fire multiple events
      for (int i = 0; i < 10; i++) {
        source.value = i * 2; // Only even numbers
      }

      // Constructor counts should STILL be 1
      expect(TrackedWhereValueNotifier.constructorCallCount, 1);
      expect(TrackedMapValueNotifier.constructorCallCount, 1);
      expect(TrackedSelectValueNotifier.constructorCallCount, 1);

      // But handlers should have been called
      expect(whereNotifier.handlerCallCount, greaterThan(0));
      expect(mapNotifier.handlerCallCount, greaterThan(0));
      expect(selectNotifier.handlerCallCount, greaterThan(0));

      selectNotifier.dispose();
      mapNotifier.dispose();
      whereNotifier.dispose();
      source.dispose();
    });

    test('chain objects have stable identity across events', () {
      final source = ValueNotifier<int>(0);
      final chain = source.where((x) => x.isEven).map((x) => 'Value: $x');

      // Store the identity hash
      final chainIdentity = identityHashCode(chain);

      // Add listener
      final values = <String>[];
      chain.addListener(() => values.add(chain.value));

      // Fire multiple events
      source.value = 2;
      source.value = 4;
      source.value = 6;

      // Chain identity should remain the same
      expect(identityHashCode(chain), chainIdentity);
      expect(values, ['Value: 2', 'Value: 4', 'Value: 6']);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });
  });

  group('Variable Assignment vs Immediate Listen', () {
    test('variable assignment allows multiple listeners', () {
      final source = ValueNotifier<int>(0);
      final chain = source.map((x) => x * 2);

      final values1 = <int>[];
      final values2 = <int>[];

      // Add two listeners to the same chain
      chain.addListener(() => values1.add(chain.value));
      chain.addListener(() => values2.add(chain.value));

      source.value = 5;
      source.value = 10;

      // Both listeners receive the same values
      expect(values1, [10, 20]);
      expect(values2, [10, 20]);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });
  });

  group('Parent Object Disposal Tests', () {
    test('disposing chain unsubscribes from source', () {
      final source = ValueNotifier<int>(0);
      final controller = TestController(source);

      final values = <String>[];
      controller.chain.addListener(() => values.add(controller.chain.value));

      // Fire events before disposal
      source.value = 2;
      source.value = 4;
      expect(values, ['Value: 2', 'Value: 4']);

      // Dispose the chain
      controller.dispose();

      // Fire events after disposal - chain should not update
      values.clear();
      source.value = 6;
      source.value = 8;

      // Values list should remain empty (no notifications)
      expect(values, isEmpty);

      source.dispose();
    });

    test('chain detaches from source when the last listener is removed', () {
      final source = _ObservableSource(0);
      final chain = source.map((x) => x * 2);

      // Add and then remove a listener.
      void listener() {}
      chain.addListener(listener);
      expect(source.hasAnyListeners, isTrue);
      source.value = 5;
      expect(chain.value, 10);

      chain.removeListener(listener);

      // With zero listeners the chain detaches from the source (no leak) but
      // `.value` is still derived from the source on read.
      expect(source.hasAnyListeners, isFalse);
      source.value = 7;
      expect(chain.value, 14);

      // Re-attaching resubscribes; the new listener only fires on the next change.
      final seen = <int>[];
      void listener2() => seen.add(chain.value);
      chain.addListener(listener2);
      expect(source.hasAnyListeners, isTrue);
      expect(chain.value, 14);
      expect(seen, isEmpty);

      source.value = 9;
      expect(chain.value, 18);
      expect(seen, [18]);

      chain.removeListener(listener2);
      expect(source.hasAnyListeners, isFalse);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });
  });

  group('Resubscription Tests', () {
    test('can add listener after removing all listeners', () {
      final source = ValueNotifier<int>(0);
      final chain = source.map((x) => x * 2);

      // First subscription
      final values1 = <int>[];
      void listener1() => values1.add(chain.value);
      chain.addListener(listener1);

      source.value = 5;
      expect(values1, [10]);

      // Remove listener
      chain.removeListener(listener1);

      // Add new listener (resubscribe)
      final values2 = <int>[];
      void listener2() => values2.add(chain.value);
      chain.addListener(listener2);

      source.value = 7;
      expect(values2, [14]); // Should work!

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });
  });

  group('Chain Stays Hot Tests', () {
    test('intermediate chain nodes process events', () {
      final source = ValueNotifier<int>(0);
      final whereChain = source.where((x) => x.isEven);
      final mapChain = whereChain.map((x) => x * 2);

      // Add listener only to the end
      final values = <int>[];
      mapChain.addListener(() => values.add(mapChain.value));

      // Fire mixed events
      source.value = 1; // Filtered out
      source.value = 2; // Passes
      source.value = 3; // Filtered out
      source.value = 4; // Passes

      expect(values, [4, 8]);

      // Both intermediate nodes stayed hot
      expect(whereChain.value, 4); // Last even value
      expect(mapChain.value, 8); // Last even value * 2

      if (mapChain is FunctionalValueNotifier) {
        (mapChain as FunctionalValueNotifier).dispose();
      }
      if (whereChain is FunctionalValueNotifier) {
        (whereChain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });
  });
}
