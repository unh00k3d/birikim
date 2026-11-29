import 'package:flutter/widgets.dart';

/// Text scale from which side-by-side layouts (paired fields, a row's value
/// column, the settings theme control, the sheet's buttons) stack instead.
/// Below it the layout is exactly the design's.
const largeTextScale = 1.5;

/// Whether the user's font size is at least [largeTextScale].
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(_probe) >= _probe * largeTextScale;

const _probe = 10.0;
