# Changelog

## Unreleased

- Renamed from `bindsmith_runtime`: import
  `package:natigen_dart_runtime/natigen_dart_runtime.dart`. `BindsmithVerify`,
  `BindsmithUnsupported`, `BindsmithPlatform` and `bindsmithPlatform` are now
  `NatigenDartVerify`, `NatigenDartUnsupported`, `NatigenDartPlatform` and
  `natigenDartPlatform`. Regenerated code uses the new names.

## 0.1.0

First public runtime: review-marker annotations, platform dispatch and
unsupported-API errors used by code bindsmith generates.
