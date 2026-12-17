import 'package:flutter_test/flutter_test.dart';
import 'package:mokibox/features/live/models/live_stream.dart';

void main() {
  test('token ditempel dengan %3F agar library RTMP tidak memecah URL', () {
    expect(
      buildPublishUrl('rtmp://live.example:11935/uabc_def', 'aaa.bbb.c-c_c'),
      'rtmp://live.example:11935/uabc_def%3Ftoken=aaa.bbb.c-c_c',
    );
  });

  test('garis miring di akhir rtmp_url dibuang', () {
    expect(buildPublishUrl('rtmp://h:11935/p/', 't'), 'rtmp://h:11935/p%3Ftoken=t');
  });
}
