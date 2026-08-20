import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/ai_model_profile.dart';
import '../../core/services/murf_service.dart';
import '../providers/app_bootstrap_provider.dart';

class PresentationGeneratorWidget extends ConsumerStatefulWidget {
  const PresentationGeneratorWidget({super.key});

  @override
  ConsumerState<PresentationGeneratorWidget> createState() => _PresentationGeneratorWidgetState();
}

class _PresentationGeneratorWidgetState extends ConsumerState<PresentationGeneratorWidget> {
  final TextEditingController _topicController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  
  String _selectedImageModel = 'SiliconFlow';
  String _selectedTextModel = 'GPT-4';
  int _slideCount = 5;
  bool _generating = false;
  bool _includeVoice = false;
  String _selectedVoice = 'en-US-natalie';
  
  final List<String> _imageModels = [
    'SiliconFlow',
    'Hypereal',
    'DALL-E',
  ];
  
  final List<String> _textModels = [
    'GPT-4',
    'Claude',
    'Gemini',
  ];
  
  final List<String> _slideCountOptions = ['3', '5', '7', '10', '15'];
  
  @override
  void dispose() {
    _topicController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _generatePresentation() async {
    final topic = _topicController.text.trim();
    final content = _contentController.text.trim();
    
    if (topic.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введіть тему презентації')),
      );
      return;
    }
    
    setState(() => _generating = true);
    
    try {
      // TODO: Implement actual presentation generation
      // This would involve:
      // 1. Generate slide content using AI text model
      // 2. Generate images for each slide using AI image model
      // 3. Optionally generate voiceover using Murf.ai
      // 4. Combine everything into a downloadable format
      
      await Future.delayed(const Duration(seconds: 3)); // Simulate generation
      
      if (!mounted) return;
      
      await _showGenerationSuccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Помилка генерації: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _generating = false);
      }
    }
  }

  Future<void> _showGenerationSuccess() async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Презентацію створено!'),
        content: const Text('Ваша презентація готова до завантаження.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрити'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _downloadPresentation();
            },
            child: const Text('Завантажити'),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadPresentation() async {
    // TODO: Implement actual download
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Завантаження презентації...')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Генератор презентацій'),
        actions: [
          IconButton(
            onPressed: _generating ? null : _generatePresentation,
            icon: _generating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(CupertinoIcons.play_fill),
            tooltip: 'Згенерувати',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionCard(
              title: 'Тема та контент',
              child: Column(
                children: [
                  TextField(
                    controller: _topicController,
                    decoration: const InputDecoration(
                      labelText: 'Тема презентації',
                      hintText: 'Введіть тему презентації',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _contentController,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Додатковий контент (опціонально)',
                      hintText: 'Додайте ключові точки, описи тощо',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 16),
            
            _buildSectionCard(
              title: 'Налаштування слайдів',
              child: Column(
                children: [
                  DropdownButtonFormField<int>(
                    value: _slideCount,
                    decoration: const InputDecoration(
                      labelText: 'Кількість слайдів',
                      border: OutlineInputBorder(),
                    ),
                    items: _slideCountOptions.map((String value) {
                      return DropdownMenuItem<int>(
                        value: int.parse(value),
                        child: Text('$value слайдів'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _slideCount = value);
                      }
                    },
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 16),
            
            _buildSectionCard(
              title: 'Моделі AI',
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    value: _selectedImageModel,
                    decoration: const InputDecoration(
                      labelText: 'Модель для зображень',
                      border: OutlineInputBorder(),
                    ),
                    items: _imageModels.map((String model) {
                      return DropdownMenuItem<String>(
                        value: model,
                        child: Text(model),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedImageModel = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _selectedTextModel,
                    decoration: const InputDecoration(
                      labelText: 'Модель для тексту',
                      border: OutlineInputBorder(),
                    ),
                    items: _textModels.map((String model) {
                      return DropdownMenuItem<String>(
                        value: model,
                        child: Text(model),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedTextModel = value);
                      }
                    },
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 16),
            
            _buildSectionCard(
              title: 'Голосовий супровід',
              child: SwitchListTile(
                title: const Text('Додати голосовий супровід'),
                subtitle: const Text('Використовувати Murf.ai для озвучки'),
                value: _includeVoice,
                onChanged: (value) {
                  setState(() => _includeVoice = value);
                },
              ),
            ),
            
            if (_includeVoice) ...[
              const SizedBox(height: 16),
              _buildSectionCard(
                title: 'Налаштування голосу',
                child: DropdownButtonFormField<String>(
                  value: _selectedVoice,
                  decoration: const InputDecoration(
                    labelText: 'Голос',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'en-US-natalie', child: Text('Natalie (English)')),
                    DropdownMenuItem(value: 'en-GB-sarah', child: Text('Sarah (British)')),
                    DropdownMenuItem(value: 'es-ES-laura', child: Text('Laura (Spanish)')),
                    DropdownMenuItem(value: 'fr-FR-chloe', child: Text('Chloé (French)')),
                    DropdownMenuItem(value: 'de-DE-hans', child: Text('Hans (German)')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedVoice = value);
                    }
                  },
                ),
              ),
            ],
            
            const SizedBox(height: 24),
            
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _generating ? null : _generatePresentation,
                icon: _generating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(CupertinoIcons.play_fill),
                label: Text(_generating ? 'Генерація...' : 'Згенерувати презентацію'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}