class ApiDefaults {
  static const endpoints = {
    'openai': 'https://api.openai.com/v1/chat/completions',
    'geminiBase': 'https://generativelanguage.googleapis.com/v1beta/models',
    'geminiGenerateContent':
        'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={key}',
    'geminiStreamGenerateContent':
        'https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse&key={key}',
    'groq': 'https://api.groq.com/openai/v1/chat/completions',
    'groqChat': 'https://api.groq.com/openai/v1/chat/completions',
    'groqTranscribe': 'https://api.groq.com/openai/v1/audio/transcriptions',
    'pollinations': 'https://gen.pollinations.ai/v1/chat/completions',
    'pollinationsChat': 'https://gen.pollinations.ai/v1/chat/completions',
    'pollinationsText': 'https://text.pollinations.ai/',
    'openrouter': 'https://openrouter.ai/api/v1/chat/completions',
    'openRouterChat': 'https://openrouter.ai/api/v1/chat/completions',
    'siliconflowImage': 'https://api.siliconflow.com/v1/images/generations',
    'siliconFlowImage': 'https://api.siliconflow.com/v1/images/generations',
    'hyperealImage': 'https://api.hypereal.cloud/api/v1/images/generate',
    'heygenBase': 'https://api.heygen.com/v3',
    'searchApi': 'https://www.searchapi.io/api/v1/search',
    'nvidia': 'https://integrate.api.nvidia.com/v1/chat/completions',
    'nvidiaChat': 'https://integrate.api.nvidia.com/v1/chat/completions',
    'json2video': 'https://api.json2video.com/v2/movies',
    'json2videoV2': 'https://api.json2video.com/v2/movies',
    'json2videoV1': 'https://api.json2video.com/v1/movies',
    'julesBase': 'https://jules.googleapis.com/v1alpha',
    'openMeteo': 'https://api.open-meteo.com/v1/forecast',
    'rss2json': 'https://api.rss2json.com/v1/api.json',
    'nominatimSearch': 'https://nominatim.openstreetmap.org/search',
    'nominatimReverse': 'https://nominatim.openstreetmap.org/reverse',
    'murfSpeech': 'https://global.api.murf.ai/v1/speech/stream',
    'murfVoices': 'https://global.api.murf.ai/v1/speech/voices',
  };

  static const keys = {
    'gemini': 'AQ.Ab8RN6Ka8JO9liMrUqtnlThj883uhgf_N1LUB-_WlvJV7dsDOg',
    'openai': '',
    'groq': '',
    'openrouter':
        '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',
    'pollinations': '',
    'siliconflow': '',
    'hypereal': '',
    'heygen': '',
    'searchapi': '',
    'firecrawl': 'fc-e96cf03868624431845b3bf3a6518f2b',
    'nvidia': '',
    'json2video': '',
    'murf': 'ap2_822f56d9-0f3e-417f-bb85-1889d5c253c0',
  };
}
