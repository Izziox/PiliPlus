#!/usr/bin/env python3
"""Run regression checks against recorded pre-migration diagnostics."""
from collections import Counter
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'ci-results'


def run_to_file(arguments, name):
    with (OUTPUT / name).open('w') as log:
        result = subprocess.run(arguments, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
    return result.returncode


def main():
    OUTPUT.mkdir(exist_ok=True)
    baseline = json.loads((ROOT / 'tool/ci_baseline.json').read_text())
    tests_status = run_to_file(
        ['flutter', '--no-version-check', 'test', '--no-pub', '--concurrency=1', '--reporter=json'],
        'tests.jsonl',
    )
    tests, suites, failures = {}, {}, []
    passed = 0
    completed = False
    for line in (OUTPUT / 'tests.jsonl').read_text().splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if event['type'] == 'suite':
            suites[event['suite']['id']] = event['suite']['path']
        elif event['type'] == 'testStart':
            tests[event['test']['id']] = event['test']
        elif event['type'] == 'testDone':
            test = tests[event['testID']]
            if event['result'] in {'failure', 'error'}:
                path = Path(suites[test['suiteID']]).relative_to(ROOT).as_posix()
                failures.append((path, test['name']))
            elif not event.get('hidden') and not event.get('skipped'):
                passed += 1
        elif event['type'] == 'done':
            completed = True
    allowed_tests = {(item['file'], item['name']) for item in baseline['tests']}
    unexpected_tests = set(failures) - allowed_tests
    analysis_status = run_to_file(['dart', 'analyze', '--format=machine'], 'analysis.txt')
    diagnostics, unexpected_analysis = [], []
    allowed_analysis = Counter(
        (item['file'], item['line'], item['column'], item['code'])
        for item in baseline['analysis']
    )
    for line in (OUTPUT / 'analysis.txt').read_text().splitlines():
        fields = line.split('|', 7)
        if len(fields) != 8 or fields[0] not in {'INFO', 'WARNING', 'ERROR'}:
            continue
        severity, _, code, filename, row, column, _, _ = fields
        relative = Path(filename).relative_to(ROOT).as_posix()
        key = (relative, int(row), int(column), code.upper())
        diagnostics.append(key)
        if severity == 'INFO' and allowed_analysis[key] > 0:
            allowed_analysis[key] -= 1
        else:
            unexpected_analysis.append(line)
    summary = {
        'passed': passed, 'failed': failures,
        'expectedFailuresNowPassing': sorted(allowed_tests - set(failures)),
        'analysisCount': len(diagnostics),
        'unexpectedTestFailures': sorted(unexpected_tests),
        'unexpectedDiagnostics': unexpected_analysis,
        'testsExitCode': tests_status, 'analysisExitCode': analysis_status,
        'complete': completed,
    }
    (OUTPUT / 'baseline-comparison.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary, indent=2))
    assert completed and tests_status in {0, 1}, 'Flutter test did not complete'
    assert not (tests_status and not failures), 'Flutter failed without reported failures'
    assert analysis_status in {0, 1} and diagnostics, 'Analyzer did not complete'
    assert not unexpected_tests and not unexpected_analysis, 'New regressions detected'


if __name__ == '__main__':
    main()
