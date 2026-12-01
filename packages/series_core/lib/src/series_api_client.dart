import 'dart:typed_data';

import 'package:dio/dio.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// 系列共用的接口客户端：请求封装、token、短信登录、退出、注销。
/// 每个 app 继承它、传入自己的后端地址，再加上自己的业务接口。
class SeriesApiClient {
  SeriesApiClient({required String baseUrl, String? token}) : _token = token {
    dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
    ));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      final t = _token;
      // 匿名的请求（比如使用统计）不带登录凭证：服务端对不上是谁
      if (t != null && options.extra[anonymousKey] != true) options.headers['Authorization'] = 'Bearer $t';
      handler.next(options);
    }));
  }

  /// 请求的 extra 里带上这个（值为 true），就不带登录凭证
  static const anonymousKey = 'anonymous';

  /// 匿名请求的选项：`dio.post(path, data: …, options: SeriesApiClient.anonymous)`
  static final anonymous = Options(extra: {anonymousKey: true});

  late final Dio dio;
  String? _token;

  set token(String? value) => _token = value;
  bool get hasToken => _token != null;

  /// 发请求并解析结果；网络错误和后端的错误信息统一转成 [ApiException]
  Future<T> request<T>(Future<Response<dynamic>> Function() req, T Function(dynamic data) parse) async {
    try {
      final res = await req();
      return parse(res.data);
    } on DioException catch (e) {
      final data = e.response?.data;
      final status = e.response?.statusCode;
      if (data is Map && data['message'] is String) {
        throw ApiException(data['message'] as String, statusCode: status);
      }
      throw ApiException('网络不太行，稍后再试', statusCode: status);
    }
  }

  Future<void> sendSms(String phone) =>
      request(() => dio.post('/auth/sms/send', data: {'phone': phone}), (_) {});

  /// 返回 token
  Future<String> smsLogin(String phone, String code) => request(
        () => dio.post('/auth/sms/login', data: {'phone': phone, 'code': code, 'device_name': 'app'}),
        (d) => (d as Map)['token'] as String,
      );

  Future<void> logout() => request(() => dio.post('/auth/logout'), (_) {});

  Future<Map<String, dynamic>> me() =>
      request(() => dio.get('/me'), (d) => Map<String, dynamic>.from((d as Map)['data'] as Map));

  Future<void> updateSettings(Map<String, dynamic> settings) =>
      request(() => dio.patch('/me/settings', data: settings), (_) {});

  Future<void> deleteAccount() => request(() => dio.delete('/me'), (_) {});

  /// 上传卡通形象（平涂墨线贴纸的 PNG，不是照片），返回新的用户信息。
  /// 服务端不收时（比如狗 App 换形象的次数用完）返回 422 和给用户看的话
  Future<Map<String, dynamic>> uploadAvatar(Uint8List png) => request(
        () => dio.post('/me/avatar',
            data: FormData.fromMap({
              'avatar': MultipartFile.fromBytes(png, filename: 'avatar.png', contentType: DioMediaType('image', 'png')),
            })),
        (d) => Map<String, dynamic>.from((d as Map)['data'] as Map),
      );

  /// 下载服务端存的卡通形象。形象地址可能在对象存储上，所以用一个不带登录凭证的请求
  Future<Uint8List> downloadAvatar(String url) => request(
        () => Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 15)))
            .get<List<int>>(url, options: Options(responseType: ResponseType.bytes)),
        (d) => Uint8List.fromList(d as List<int>),
      );
}
