import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

import '../storage/session_store.dart';
import '../../shared/widgets/material_symbols.dart';
import '../notifications/notification_service.dart';

part 'parts/ad_block_state.dart';
part 'parts/browser_state.dart';
part 'parts/activity_state.dart';
part 'parts/tabs_state.dart';
part 'parts/game_models.dart';
part 'parts/downloads_state.dart';
