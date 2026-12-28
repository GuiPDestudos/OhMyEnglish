/// Aula de conversação curta, no formato da API.
Map<String, dynamic> conversationLesson({bool withVocab = false}) => {
      'id': 'travel-09',
      'trackId': 'travel',
      'order': 9,
      'title': 'Talk: hotel',
      'level': 1,
      'kind': 'conversation',
      'speakingEnabled': true,
      'vocab': [
        if (withVocab)
          {
            'id': 'v1',
            'term': 'reservation',
            'meaningPt': 'reserva',
            'emoji': '🛎️',
            'imageQuery': 'hotel desk',
            'example': 'I have a reservation.',
          },
      ],
      'conversation': {
        'characterName': 'Sam',
        'characterEmoji': '🧑',
        'settingPt': 'Você chega à recepção do hotel.',
        'turns': [
          {
            'id': 't1',
            'text': 'Hi! Do you have a reservation?',
            'translationPt': 'Oi! Você tem reserva?',
            'goalPt': 'Diga que você tem uma reserva.',
            'hint': 'Yes, I...',
            'answers': ['I have a reservation', 'Yes, I do'],
            'feedbackPt': '"I do" sozinho já responde.',
          },
          {
            'id': 't2',
            'text': 'What is your name?',
            'translationPt': 'Qual é o seu nome?',
            'goalPt': 'Diga o seu nome.',
            'hint': 'My name...',
            'answers': ['My name is {*}'],
            'feedbackPt': 'Perfeito.',
          },
        ],
      },
    };
