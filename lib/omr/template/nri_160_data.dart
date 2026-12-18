/// Embedded copy of `nri_160.json` so pure-Dart callers and background isolates
/// can load the measured canonical template synchronously without Flutter assets.
const String nri160TemplateJson = r'''
{
  "id": "nri_160",
  "canonicalWidth": 832.0,
  "canonicalHeight": 1172.0,
  "defaultScale": 2.5,
  "border": {
    "left": 38.0,
    "top": 38.0,
    "right": 791.5,
    "bottom": 1132.5
  },
  "bubbleRadius": 7.5,
  "questionCount": 160,
  "optionCount": 4,
  "optionLabels": ["A", "B", "C", "D"],
  "ruleLinesY": [38.0, 153.0, 246.5, 343.5, 387.0, 1132.5],
  "verificationRuleLinesY": [153.0, 246.5, 343.5, 387.0],
  "headerTextRect": {
    "left": 133.0,
    "top": 44.0,
    "width": 531.0,
    "height": 103.0
  },
  "codeRect": {
    "left": 676.5,
    "top": 47.9,
    "width": 95.2,
    "height": 95.2
  },
  "rowYs": [
    430.0, 452.0, 474.0, 496.0, 518.0,
    548.0, 572.0, 594.0, 616.0, 638.0,
    668.0, 690.0, 712.0, 734.0, 756.0,
    788.0, 810.0, 832.0, 854.0, 876.0,
    906.0, 928.0, 950.0, 974.0, 996.0,
    1026.0, 1048.0, 1070.0, 1092.0, 1114.0
  ],
  "blocks": [
    {
      "index": 0,
      "firstQuestion": 1,
      "rowCount": 30,
      "optionXs": [80.0, 98.0, 116.0, 134.0]
    },
    {
      "index": 1,
      "firstQuestion": 31,
      "rowCount": 30,
      "optionXs": [202.0, 220.0, 238.0, 256.0]
    },
    {
      "index": 2,
      "firstQuestion": 61,
      "rowCount": 30,
      "optionXs": [324.0, 342.0, 360.0, 378.0]
    },
    {
      "index": 3,
      "firstQuestion": 91,
      "rowCount": 30,
      "optionXs": [446.0, 464.0, 482.0, 500.0]
    },
    {
      "index": 4,
      "firstQuestion": 121,
      "rowCount": 30,
      "optionXs": [568.0, 586.0, 604.0, 622.0]
    },
    {
      "index": 5,
      "firstQuestion": 151,
      "rowCount": 10,
      "optionXs": [692.0, 709.0, 727.0, 744.0]
    }
  ]
}
''';
