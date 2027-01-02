## 0.1.1

Fusion annotations:
* Add `ModifyFuse` annotation for changing the fusible types within a
  specific binding: add types to the `Fuse` types of the module (`AddFuse`),
  remove types from them (`IgnoreFuse`), or list all the fusible types
  (`FuseOnly`).

Type Inspection annotations:
* Add `CheckFusion` annotation for requesting a fusion report for a
  binding. A binding with any inspection annotation is checked for the
  pattern matches, the constructions and the type classes, and a kind
  without an annotation reports all its occurrences.
* Add `InspectPatternMatches` and `InspectAllocations` annotations for
  inspecting types pattern-matched (scrutinized) and allocated (constructed)
  within a binding.
* Add `InspectTypeClasses` annotations for type class dictionary inspection
  within a binding.
* Add `PermitCalls` annotation for permitting the pattern matches and the
  constructions at the calls to functions that are not inlined.

Core Inspection annotations:
* Add `MaxCoreSize` annotation to report if core size of a binding
  exceeds a certain threashold.
* Add `DumpCore` annotation to write the optimized core of a binding to a
  file.
* Add `DumpCorePasses` annotation to write the core of a binding to a file
  after every Core-to-core pass.

## 0.1.0

* Initial release
