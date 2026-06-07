import 'package:flutter/material.dart';

class NeuralSparkIcon extends StatelessWidget {
  const NeuralSparkIcon({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.red.shade500,
          Colors.amber.shade500,
          Colors.green.shade500,
          Colors.blue.shade500,
        ],
      ).createShader(bounds),
      child: Icon(Icons.auto_awesome_rounded, size: size, color: Colors.white),
    );
  }
}

class DottedComposeIcon extends StatelessWidget {
  const DottedComposeIcon({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.blur_on_rounded, size: size, color: color),
          Icon(Icons.edit_rounded, size: size * .54, color: color),
        ],
      ),
    );
  }
}
