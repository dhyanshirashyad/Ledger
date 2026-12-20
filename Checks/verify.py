"""Read-only Windows preflight. pip install tree-sitter tree-sitter-swift openstep-parser"""
from pathlib import Path
import json
import plistlib
import xml.etree.ElementTree as ET
from datetime import datetime
from uuid import UUID

from openstep_parser import OpenStepDecoder
from tree_sitter import Language, Parser
import tree_sitter_swift

root = Path(__file__).resolve().parent.parent
project = OpenStepDecoder.ParseFromFile((root/'Ledger.xcodeproj/project.pbxproj').open())
objects = project['objects']
targets = {o['name']: o for o in objects.values() if o['isa'] == 'PBXNativeTarget'}
target = targets['Ledger']
scheme = ET.parse(root/'Ledger.xcodeproj/xcshareddata/xcschemes/Ledger.xcscheme')
for ref in scheme.iter('BuildableReference'):
    assert objects[ref.get('BlueprintIdentifier')]['name'] == ref.get('BlueprintName')
assert scheme.find('.//TestableReference[@skipped="NO"]/BuildableReference').get('BlueprintName') == 'LedgerStorageTests'
assert all(len(key) == 24 for key in objects)
for key in objects[target['buildConfigurationList']]['buildConfigurations']:
    config = objects[key]['buildSettings']
    assert config['LEDGER_HEALTH'] == 'NO' and '$(inherited)' in config['SWIFT_ACTIVE_COMPILATION_CONDITIONS']
    assert config['HEALTH_FLAG_YES'] == 'LEDGER_HEALTH'
    assert plistlib.loads((root/config['HEALTH_FILE_YES']).read_bytes())['com.apple.developer.healthkit']
    for purpose in ('Share','Update'):
        assert config['INFOPLIST_KEY_NSHealth'+purpose+'UsageDescription']
    assert not config['PRODUCT_BUNDLE_IDENTIFIER'].startswith('com.kabouzeid.')
for key in objects[objects[project['rootObject']]['buildConfigurationList']]['buildConfigurations']:
    config = objects[key]['buildSettings']
    assert 'LEDGER' in config['SWIFT_ACTIVE_COMPILATION_CONDITIONS'].split()
    assert float(config['IPHONEOS_DEPLOYMENT_TARGET']) >= 17
assert objects[targets['LedgerStorageTests']['fileSystemSynchronizedGroups'][0]]['path'] == 'LedgerStorageTests'
assert target['name'] == 'Ledger'
assert objects[target['fileSystemSynchronizedGroups'][0]]['path'] == 'Ledger'
for key in objects[project['rootObject']]['buildConfigurationList'], target['buildConfigurationList']:
    assert len(objects[key]['buildConfigurations']) == 2
for phase in target['buildPhases']:
    for file in objects[phase]['files']:
        assert objects[objects[file]['fileRef']]['isa'] == 'PBXFileReference'
sources = [root/o['path'] for o in objects.values() if o.get('lastKnownFileType') == 'sourcecode.swift']
assert len(sources) == 18 and all(p.is_file() for p in sources)
assert set(sources) == {root/objects[objects[entry]['fileRef']]['path']
                        for phase in target['buildPhases'] if objects[phase]['isa'] == 'PBXSourcesBuildPhase'
                        for entry in objects[phase]['files']}
new = list(root.glob('Ledger*/**/*.swift')) + [root/'Package.swift']
parser = Parser(Language(tree_sitter_swift.language()))
for path in new:
    tree = parser.parse(path.read_bytes())
    assert not tree.root_node.has_error, path
print(f"Project references valid. Swift syntax parsed for {len(new)} files.")

folder = root/'Ledger/Ledger.xcdatamodeld'
name = plistlib.loads((folder/'.xccurrentversion').read_bytes())['_XCCurrentVersionName']
model = ET.parse(folder/name/'contents')
old = ET.parse(root/'WorkoutDataKit/WorkoutData.xcdatamodeld/WorkoutData v4.xcdatamodel/contents')
entities = {e.get('name'): e for e in model.findall('entity')}
for name, entity in entities.items():
    if name == 'LedgerPreferences':
        assert entity.get('representedClassName') == 'NSManagedObject'
    else:
        assert entity.get('codeGenerationType') == 'category'
        assert entity.get('representedClassName') == '.' + name
        assert any(source.stem == name for source in sources)
    for relation in entity.findall('relationship'):
        other = entities[relation.get('destinationEntity')]
        assert any(r.get('name') == relation.get('inverseName') and r.get('inverseName') == relation.get('name')
                   for r in other.findall('relationship'))
for original in old.findall('entity'):
    new_entity = entities[original.get('name')]
    for field in original:
        assert any(f.attrib == field.attrib for f in new_entity), field.attrib
for key, fields in [('Workout',['restUntil','routineID']),('WorkoutExercise',['snapshot','superset']),
                    ('WorkoutSet',['reserve','rightResult','leftTarget','rightTarget']),('LedgerPreferences',['payload'])]:
    assert set(fields) <= {field.get('name') for field in entities[key].findall('attribute')}
print("Core Data XML retains all seven Iron entities and their field definitions.")

def check(workouts):
    ids = set()
    dates = set()
    results = 0
    for session in workouts:
        a, b = [datetime.fromisoformat(session[k]) for k in ('start','end')]
        assert a <= b and a not in dates
        dates.add(a)
        for block in session['exercises']:
            for result in block['sets']:
                assert 0 <= result['weight'] <= 99999
                assert 0 <= result['repetitions'] <= 9999
                assert 1 <= result.get('rpe',1) <= 10
                results += 1
        for row in [session] + session['exercises'] + [r for x in session['exercises'] for r in x['sets']]:
            if 'uuid' in row:
                assert UUID(row['uuid']) not in ids
                ids.add(UUID(row['uuid']))
    return len(dates), results

fixtures = root/'IronTests'
seen = []
for version, expected in enumerate([(209,3260),(246,3897),(246,3897)],1):
    data = json.loads((fixtures/f'iron_backups/v{version}.ironbackup').read_bytes())
    assert data['version'] == version
    workouts = data['workouts']
    assert check(workouts) == expected
    seen.append({w.get('uuid') for w in workouts})
assert len(seen[1] & seen[2]) == 246
assert check(json.loads((fixtures/'workout_data.json').read_bytes())) == (203,3182)
try:
    check(json.loads((fixtures/'workout_data_start_end_missing.json').read_bytes()))
except KeyError as failure:
    assert failure.args[0] in ('start','end')
else:
    raise AssertionError('Expected incomplete date fixture')
print("Five source fixture contracts checked, including 246 overlapping IDs and missing dates.")
