import 'package:material_ui/material_ui.dart';

/// Pantalla de una lección. Vacía hasta B11-8a; la ruta `/app/lecciones/:id` la conecta E0-10.
class LessonScreen extends StatelessWidget {
  const LessonScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => const Scaffold();
}
