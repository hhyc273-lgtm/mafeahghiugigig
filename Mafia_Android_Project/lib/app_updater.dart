import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class AppUpdater {
  static const _releasesUrl =
      'https://api.github.com/repos/hhyc273-lgtm/mafeahghiugigig/releases?per_page=20';

  static Future<Map<String, dynamic>?> availableUpdate() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final response = await http.get(
        Uri.parse(_releasesUrl),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;

      final releases = jsonDecode(response.body);
      if (releases is! List) return null;
      for (final item in releases) {
        if (item is! Map) continue;
        final release = Map<String, dynamic>.from(item);
        if (release['draft'] == true || release['prerelease'] != true) {
          continue;
        }
        final tag = release['tag_name']?.toString() ?? '';
        final match = RegExp(r'^beta-(\d+)$').firstMatch(tag);
        if (match == null) continue;
        final build = int.tryParse(match.group(1)!) ?? 0;
        if (build <= currentBuild) return null;
        final assets = release['assets'];
        if (assets is! List) return null;
        for (final asset in assets) {
          if (asset is Map &&
              asset['name'] == 'app-release.apk' &&
              asset['browser_download_url'] is String) {
            return {
              'version': release['name']?.toString() ?? tag,
              'build': build,
              'url': asset['browser_download_url'].toString(),
            };
          }
        }
      }
    } catch (_) {
      // Update checks must never prevent the game from starting.
    }
    return null;
  }

  static Future<void> downloadAndInstall(
    String url,
    void Function(String message) onStatus,
  ) async {
    final response = await http.get(Uri.parse(url))
        .timeout(const Duration(minutes: 3));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw Exception('تعذر تنزيل ملف التحديث.');
    }

    final directory = await getTemporaryDirectory();
    final apk = File('${directory.path}/mafia-update.apk');
    await apk.writeAsBytes(response.bodyBytes, flush: true);
    onStatus('تم التنزيل. افتح نافذة تثبيت التحديث...');
    final result = await OpenFilex.open(
      apk.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw Exception(
        'لم يستطع أندرويد فتح المثبّت. اسمح لهذا التطبيق بتثبيت التطبيقات من هذا المصدر ثم أعد المحاولة.',
      );
    }
  }
}

Future<void> showUpdateIfAvailable(BuildContext context) async {
  final update = await AppUpdater.availableUpdate();
  if (!context.mounted || update == null) return;

  var downloading = false;
  var status = 'يتوفر إصدار جديد من MAFIA.';
  await showDialog<void>(
    context: context,
    barrierDismissible: !downloading,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF151515),
              title: const Text(
                'تحديث جديد متاح',
                style: TextStyle(color: Color(0xFFFFD84A)),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(update['version'].toString()),
                  const SizedBox(height: 10),
                  Text(status, textAlign: TextAlign.center),
                  if (downloading) ...[
                    const SizedBox(height: 16),
                    const CircularProgressIndicator(
                      color: Color(0xFFFFC928),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: downloading
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('لاحقاً'),
                ),
                ElevatedButton(
                  onPressed: downloading
                      ? null
                      : () async {
                          setDialogState(() {
                            downloading = true;
                            status = 'جارٍ تنزيل التحديث...';
                          });
                          try {
                            await AppUpdater.downloadAndInstall(
                              update['url'].toString(),
                              (message) {
                                if (dialogContext.mounted) {
                                  setDialogState(() => status = message);
                                }
                              },
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          } catch (error) {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                downloading = false;
                                status = error.toString().replaceFirst(
                                  'Exception: ',
                                  '',
                                );
                              });
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC928),
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('تنزيل وتثبيت'),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
).firstMatch(tag);
        if (match == null) continue;
        final build = int.tryParse(match.group(1)!) ?? 0;
        if (build <= currentBuild) return null;
        final assets = release['assets'];
        if (assets is! List) return null;
        for (final asset in assets) {
          if (asset is Map &&
              asset['name'] == 'app-release.apk' &&
              asset['browser_download_url'] is String) {
            return {
              'version': release['name']?.toString() ?? tag,
              'build': build,
              'url': asset['browser_download_url'].toString(),
            };
          }
        }
      }
    } catch (_) {
      // Update checks must never prevent the game from starting.
    }
    return null;
  }

  static Future<void> downloadAndInstall(
    String url,
    void Function(String message) onStatus,
  ) async {
    final response = await http.get(Uri.parse(url))
        .timeout(const Duration(minutes: 3));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw Exception('تعذر تنزيل ملف التحديث.');
    }

    final directory = await getTemporaryDirectory();
    final apk = File('${directory.path}/mafia-update.apk');
    await apk.writeAsBytes(response.bodyBytes, flush: true);
    onStatus('تم التنزيل. افتح نافذة تثبيت التحديث...');
    final result = await OpenFilex.open(
      apk.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw Exception(
        'لم يستطع أندرويد فتح المثبّت. اسمح لهذا التطبيق بتثبيت التطبيقات من هذا المصدر ثم أعد المحاولة.',
      );
    }
  }
}

Future<void> showUpdateIfAvailable(BuildContext context) async {
  final update = await AppUpdater.availableUpdate();
  if (!context.mounted || update == null) return;

  var downloading = false;
  var status = 'يتوفر إصدار جديد من MAFIA.';
  await showDialog<void>(
    context: context,
    barrierDismissible: !downloading,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF151515),
              title: const Text(
                'تحديث جديد متاح',
                style: TextStyle(color: Color(0xFFFFD84A)),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(update['version'].toString()),
                  const SizedBox(height: 10),
                  Text(status, textAlign: TextAlign.center),
                  if (downloading) ...[
                    const SizedBox(height: 16),
                    const CircularProgressIndicator(
                      color: Color(0xFFFFC928),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: downloading
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('لاحقاً'),
                ),
                ElevatedButton(
                  onPressed: downloading
                      ? null
                      : () async {
                          setDialogState(() {
                            downloading = true;
                            status = 'جارٍ تنزيل التحديث...';
                          });
                          try {
                            await AppUpdater.downloadAndInstall(
                              update['url'].toString(),
                              (message) {
                                if (dialogContext.mounted) {
                                  setDialogState(() => status = message);
                                }
                              },
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          } catch (error) {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                downloading = false;
                                status = error.toString().replaceFirst(
                                  'Exception: ',
                                  '',
                                );
                              });
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC928),
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('تنزيل وتثبيت'),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
