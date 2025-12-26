# Antigravity two-agent controller (Reviewer + Executor)
# Files created/used by this controller:
#  - rules.json
#  - workflow.json
#  - state.json
#  - tasks.json
#  - error.log   (place the Flutter/Dart error log here)
#  - repo_root/  (path to your Flutter project root, default: ../Main_app)
#
# Purpose: parse Dart/Flutter build logs, generate tasks, attempt safe automatic
# fixes (add imports, generate simple constructors, close unmatched braces),
# and write patches back to files. Tasks that look risky are left for manual review.
#
# Usage:
# 1. Put this script in a folder next to your repo or adjust REPO_ROOT.
# 2. Save the Dart error log to error.log (copy-paste the console output).
# 3. Run: python antigravity_agent_controller.py
# 4. Inspect tasks.json for review items and check modified files in repo.

import json
import os
import re
import shutil
from pathlib import Path

# ---------- CONFIG ----------
REPO_ROOT = Path(os.getenv('REPO_ROOT', '../Main_app')).resolve()  # adjust if needed
ERROR_LOG = Path('error.log')
RULES_FILE = Path('rules.json')
WORKFLOW_FILE = Path('workflow.json')
STATE_FILE = Path('state.json')
TASKS_FILE = Path('tasks.json')
BACKUP_DIR = Path('_repo_backup')

# Default mapping for common missing types -> imports
# Update this mapping if your project uses different packages.
DEFAULT_IMPORT_MAP = {
    'DeviceConnectionState': 'package:flutter_reactive_ble/flutter_reactive_ble.dart',
    'DiscoveredDevice': 'package:flutter_reactive_ble/flutter_reactive_ble.dart',
    'DiscoveredCharacteristic': 'package:flutter_reactive_ble/flutter_reactive_ble.dart',
    'QualifiedCharacteristic': 'package:flutter_reactive_ble/flutter_reactive_ble.dart',
    '_ble': 'package:flutter_reactive_ble/flutter_reactive_ble.dart',
    'StreamController': 'dart:async',
    'StreamSubscription': 'dart:async',
    'Timer': 'dart:async',
    'Permission': 'package:permission_handler/permission_handler.dart',
}

# Safety limits
MAX_AUTOFIXES_PER_RUN = 50

# ---------- HELPERS ----------

def ensure_backup():
    if not BACKUP_DIR.exists():
        shutil.copytree(REPO_ROOT, BACKUP_DIR)
        print(f'Backup of repo created at {BACKUP_DIR}')
    else:
        print(f'Backup already exists at {BACKUP_DIR}')


def load_text_file(p: Path):
    if not p.exists():
        return ''
    return p.read_text(encoding='utf-8')


def save_json(p: Path, data):
    p.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding='utf-8')


def parse_error_log(log_text: str):
    # Returns list of error dicts: {file, line, message, kind, symbol}
    errors = []
    # split lines and scan for patterns
    lines = log_text.splitlines()
    file_line_re = re.compile(r"^(.*?):(\d+):(\d+):\s+Error:\s+(.*)$")
    undefined_name_re = re.compile(r"Undefined name '([^']+)'\.")
    isnt_a_type_re = re.compile(r"'([^']+)' isn't a type\.")
    final_field_re = re.compile(r"Final field '([^']+)' is not initialized\.")
    cant_find_re = re.compile(r"Can't find '\)' to match '('\.")

    for i, line in enumerate(lines):
        m = file_line_re.match(line)
        if m:
            file_path, lineno, col, message = m.group(1), int(m.group(2)), int(m.group(3)), m.group(4).strip()
            kind = 'generic'
            symbol = None
            m1 = undefined_name_re.search(message)
            m2 = isnt_a_type_re.search(message)
            m3 = final_field_re.search(message)
            m4 = cant_find_re.search(message)
            if m1:
                kind = 'undefined_name'
                symbol = m1.group(1)
            elif m2:
                kind = 'isnt_a_type'
                symbol = m2.group(1)
            elif m3:
                kind = 'final_field_uninitialized'
                symbol = m3.group(1)
            elif m4:
                kind = 'unmatched_parenthesis'
            errors.append({'file': file_path.replace('\\', '/'), 'line': lineno, 'col': col, 'message': message, 'kind': kind, 'symbol': symbol})
    # Fallback: look for other patterns like "Can't have modifier 'static' here." that indicate syntax/position issues
    for i, line in enumerate(lines):
        if "Can't have modifier 'static' here." in line:
            # try to capture file from earlier context
            # naive: find preceding file:... line
            j = i-1
            while j >=0 and not file_line_re.match(lines[j]):
                j -=1
            if j>=0:
                m = file_line_re.match(lines[j])
                if m:
                    errors.append({'file': m.group(1).replace('\\','/'), 'line': int(m.group(2)), 'col': int(m.group(3)), 'message': "invalid_modifier_static", 'kind':'invalid_modifier'})
    return errors


def group_errors(errors):
    grouped = {}
    for e in errors:
        f = e['file']
        grouped.setdefault(f, []).append(e)
    return grouped


# ---------- REVIEWER ----------

def reviewer_main(error_log_text):
    errors = parse_error_log(error_log_text)
    grouped = group_errors(errors)
    # Create task items
    tasks = []
    for file, errs in grouped.items():
        for e in errs:
            task = {
                'file': file,
                'line': e.get('line'),
                'kind': e.get('kind'),
                'symbol': e.get('symbol'),
                'message': e.get('message'),
                'status': 'pending',
                'suggested_action': suggest_action(e)
            }
            tasks.append(task)
    return tasks


def suggest_action(error):
    kind = error.get('kind')
    symbol = error.get('symbol')
    if kind == 'undefined_name':
        imp = DEFAULT_IMPORT_MAP.get(symbol)
        if imp:
            return f"add_import:{imp}"
        else:
            return 'investigate_missing_symbol'
    if kind == 'isnt_a_type':
        imp = DEFAULT_IMPORT_MAP.get(symbol)
        if imp:
            return f"add_import:{imp}"
        else:
            return 'type_missing_or_package_changed'
    if kind == 'final_field_uninitialized':
        return 'generate_constructor_or_init_fields'
    if kind == 'unmatched_parenthesis':
        return 'fix_syntax_unmatched_parenthesis'
    if kind == 'invalid_modifier':
        return 'move_constants_to_top_of_class_or_remove_static_modifiers'
    return 'manual_review'


# ---------- EXECUTOR (auto-patch functions) ----------

def add_import_to_file(file_path: Path, import_path: str):
    text = load_text_file(file_path)
    if not text:
        return False, 'file_missing'
    # if import already present, skip
    if import_path in text:
        return False, 'import_already_present'
    # Heuristic: insert after package: line or after existing imports
    lines = text.splitlines()
    insert_at = 0
    for i, l in enumerate(lines[:30]):
        if l.strip().startswith('import'):
            insert_at = i+1
    if insert_at == 0:
        # try after first line if it is 'part of' or 'library' or after package declaration
        insert_at = 0
    import_stmt = f"import '{import_path}';"
    lines.insert(insert_at, import_stmt)
    new_text = '\n'.join(lines)
    file_path.write_text(new_text, encoding='utf-8')
    return True, 'import_added'


def generate_constructor_for_class(file_path: Path):
    text = load_text_file(file_path)
    if not text:
        return False, 'file_missing'
    # Find first class with fields that have 'final' and no constructor
    class_re = re.compile(r'class\s+(\w+)\s*\{', re.MULTILINE)
    m = class_re.search(text)
    if not m:
        return False, 'no_class_found'
    class_name = m.group(1)
    # Extract the class block roughly
    start = m.start()
    # find matching closing brace for class by simple brace scanning
    brace_count = 0
    end = None
    for i in range(start, len(text)):
        if text[i] == '{':
            brace_count +=1
        elif text[i] == '}':
            brace_count -=1
            if brace_count == 0:
                end = i
                break
    if end is None:
        return False, 'no_class_end_found'
    class_block = text[start:end+1]
    # find final fields
    final_field_re = re.compile(r'final\s+([\w\?<>\[\]]+)\s+(\w+);')
    fields = final_field_re.findall(class_block)
    if not fields:
        return False, 'no_final_fields'
    # Build constructor text
    params = []
    assigns = []
    for t, n in fields:
        # make required if non-nullable
        if '?' in t or 'int?' in t or 'double?' in t:
            params.append(f'this.{n}')
        else:
            params.append(f'required this.{n}')
    constructor = "
  {}({{
    {}
  }});
".format(class_name, ",
    ".join(params))
