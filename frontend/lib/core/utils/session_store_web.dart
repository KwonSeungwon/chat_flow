// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

/// 탭(세션) 동안만 남는 값. 저장소가 막혀 있으면 예외를 그대로 던진다. 부르는 쪽이 판단한다.
String? readSessionValue(String key) => html.window.sessionStorage[key];

void writeSessionValue(String key, String value) =>
    html.window.sessionStorage[key] = value;
