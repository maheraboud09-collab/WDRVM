# WDRVM Industrial Simulator — Release candidate

This branch adds an animated, interactive multi-sector production simulator to the actual Android web payload (wdrvm-cloud.html).

## Included
- Textile, food, steel, chemical, energy, and wind-energy scenario profiles.
- Animated four-stage production flow.
- Editable throughput, downtime, waste, and proposed downtime improvement assumptions.
- Live calculation of good output and estimated improvement.
- Arabic speech explanation using device speech synthesis when available.
- CSV export of scenario assumptions and calculated results.

## Data and safety boundaries
- All simulator values are user-entered assumptions; they are not PLC/SCADA telemetry.
- The simulator does not control machinery and must not be used as a safety interlock.
- Cloud AI and plant connectivity remain separate integrations requiring a configured secure service and customer-side gateway.
- Existing app data, previous branches, and existing release artifacts are not deleted or overwritten.

## Android build
The Android Actions workflow builds this branch when pushed and publishes a debug APK artifact for device testing. A debug APK is not a Play Store production release and may not update an existing installation if its application ID or signing certificate differs.
