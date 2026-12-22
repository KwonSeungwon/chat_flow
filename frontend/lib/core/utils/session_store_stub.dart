/// 웹이 아닌 플랫폼에는 sessionStorage가 없다.
String? readSessionValue(String key) => null;

void writeSessionValue(String key, String value) {}
