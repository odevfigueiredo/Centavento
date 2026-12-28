import csv
import json
from pathlib import Path

translations_dir = Path(__file__).resolve().parent
csv_path = translations_dir / 'translations.csv'
generated_dir = translations_dir / 'generated'
generated_dir.mkdir(exist_ok=True)

print("Reading", csv_path)

# Read the CSV file
with csv_path.open(encoding='utf-8', newline='') as file:
    reader = csv.reader(file)
    rows = list(reader)

# Get the header row containing the languages
languages = rows[0][1:]

# Generate the output files
current_lang_index = 1
for lang in languages:
    print("Current Language - " + lang)
    current_lang_data = {}
    for row in rows[2:]:
        if row[current_lang_index]=="": continue
        current_lang_data[row[0]] = row[current_lang_index]

    # Write the JSON file
    with (generated_dir / (lang + '.json')).open('w', encoding='utf-8') as file:
        json.dump(current_lang_data, file, indent=2, ensure_ascii=False)

    current_lang_index += 1

print("Done!")
