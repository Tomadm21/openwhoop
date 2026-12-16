/// Identity comes from the store's writer, never a user-editable watch name.
/// The health plugin exposes Android packageName as sourceName.
enum WorkoutSource {
  garmin(
    'Garmin Connect',
    'com.garmin.android.apps.connectmobile',
    'com.garmin.connect.mobile',
  ),
  fitbit(
    'Google Health (Fitbit)',
    'com.fitbit.FitbitMobile',
    'com.fitbit.FitbitMobile',
  ),
  samsung(
    'Samsung Health',
    'com.sec.android.app.shealth',
    'com.samsung.health',
  ),
  appleWatch('Apple Watch', null, null);

  const WorkoutSource(this.label, this.androidPackage, this.appleBundle);
  final String label;
  final String? androidPackage, appleBundle;
}
