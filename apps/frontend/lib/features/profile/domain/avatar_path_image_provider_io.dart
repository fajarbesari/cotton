import 'dart:io';

import 'package:flutter/painting.dart';

/// Returns a [FileImage] for a local file [path].
ImageProvider? fileImageProviderFromPath(String path) => FileImage(File(path));
