import 'package:flutter/material.dart';

class CustomLoader extends StatelessWidget {
  final double? width;
  final double? height;
  final Color? color;

  const CustomLoader({super.key, this.width, this.height, this.color});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'lib/imgs/oiia.gif',
      width: (width ?? 50) * 2,
      height: (height ?? 50) * 2,
      fit: BoxFit.contain,
    );
  }
}
