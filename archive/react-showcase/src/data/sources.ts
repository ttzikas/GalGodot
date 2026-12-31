// Embedded verbatim source of every text deliverable in godot/ (bundled into the page so it works offline).

import projectGodot from '../../godot/project.godot?raw';
import exportPresets from '../../godot/export_presets.cfg?raw';
import gitignore from '../../godot/.gitignore?raw';
import readmeMd from '../../godot/README.md?raw';
import creditsMd from '../../godot/CREDITS.md?raw';
import assetListMd from '../../godot/ASSET_LIST.md?raw';
import manifestJson from '../../godot/assets/asset_manifest.json?raw';
import audioReadme from '../../godot/assets/audio/README.md?raw';
import audioCredits from '../../godot/assets/audio/CREDITS.md?raw';
import designDocMd from '../../godot/docs/NETWORKING_AND_DATA_SCHEMA.md?raw';
import phase2DocMd from '../../godot/docs/PHASE2_CHARACTER_VALIDATION.md?raw';
import tableDocMd from '../../godot/docs/TABLE_SESSION.md?raw';
import tableSessionGd from '../../godot/scripts/ui/table_session.gd?raw';
import tableSessionTscn from '../../godot/scenes/table/TableSession.tscn?raw';
import testTableGd from '../../godot/tests/test_table_session.gd?raw';

import charValidatorGd from '../../godot/scripts/rules/character_validator.gd?raw';
import rulesMetaGd from '../../godot/scripts/rules/rules_meta_2024.gd?raw';
import lanProjectionGd from '../../godot/scripts/net/lan_projection.gd?raw';
import gameStateGd from '../../godot/scripts/autoload/game_state.gd?raw';
import saveManagerGd from '../../godot/scripts/autoload/save_manager.gd?raw';
import networkManagerGd from '../../godot/scripts/autoload/network_manager.gd?raw';
import audioManagerGd from '../../godot/scripts/autoload/audio_manager.gd?raw';
import uiMainMenuGd from '../../godot/scripts/ui/main_menu.gd?raw';
import creatorTscn from '../../godot/scenes/character/character_creator.tscn?raw';
import creatorGd from '../../godot/scenes/character/character_creator.gd?raw';
import testValidatorGd from '../../godot/tests/test_character_validator.gd?raw';
import classesJson from '../../godot/data/rules_2024/classes_2024.json?raw';
import backgroundsJson from '../../godot/data/rules_2024/backgrounds_2024.json?raw';
import scenariosReadme from '../../godot/data/scenarios/README.md?raw';
import schemaValidation from '../../godot/schemas/validation_result.schema.json?raw';
import exValidation from '../../godot/examples/sample_validation_result.json?raw';

import mainMenuTscn from '../../godot/scenes/main_menu/main_menu.tscn?raw';
import mainMenuGd from '../../godot/scenes/main_menu/main_menu.gd?raw';
import roomTscn from '../../godot/scenes/room/room.tscn?raw';
import roomGd from '../../godot/scenes/room/room.gd?raw';

import parchmentThemeGd from '../../godot/scripts/ui/parchment_theme.gd?raw';
import saveStoreGd from '../../godot/scripts/core/save_store.gd?raw';
import webFileBridgeGd from '../../godot/scripts/core/web_file_bridge.gd?raw';

import netSessionGd from '../../godot/networking/net_session.gd?raw';
import roomCodeGd from '../../godot/networking/room_code.gd?raw';
import packetPolicyGd from '../../godot/networking/packet_policy.gd?raw';
import lanBeaconGd from '../../godot/networking/lan_beacon.gd?raw';

import schemaCharacter from '../../godot/schemas/character.schema.json?raw';
import schemaMap from '../../godot/schemas/map_state.schema.json?raw';
import schemaCampaign from '../../godot/schemas/campaign_state.schema.json?raw';
import schemaProjection from '../../godot/schemas/player_projection.schema.json?raw';
import schemaChronicle from '../../godot/schemas/chronicle_summary.schema.json?raw';
import schemaTranscript from '../../godot/schemas/transcript.schema.json?raw';
import schemaExport from '../../godot/schemas/export_bundle.schema.json?raw';
import schemaNet from '../../godot/schemas/net_message.schema.json?raw';

import testScaffoldGd from '../../godot/tests/test_phase1_scaffold.gd?raw';
import testLiveGd from '../../godot/tests/test_lan_live.gd?raw';
import runLiveSh from '../../godot/tools/run_live_lan_test.sh?raw';
import validateSchemasPy from '../../godot/tools/validate_schemas.py?raw';
import buildManifestPy from '../../godot/tools/build_asset_manifest.py?raw';

import exChar from '../../godot/examples/sample_character.json?raw';
import exMap from '../../godot/examples/sample_map_state.json?raw';
import exCampaign from '../../godot/examples/sample_campaign_state.json?raw';
import exProj from '../../godot/examples/sample_player_projection.json?raw';
import exExp from '../../godot/examples/sample_export_bundle.json?raw';
import exChron from '../../godot/examples/sample_chronicle_summary.json?raw';
import exTrans from '../../godot/examples/sample_transcript.json?raw';
import exNet from '../../godot/examples/sample_net_message.json?raw';
import exGodotBundle from '../../godot/examples/godot_exported_profile.json?raw';

export interface SourceFile {
  zipPath: string; // path inside unzipped Godot project root
  label: string;
  group: 'Godot Project' | 'Main Menu Scene' | 'Room Scene' | 'Character Rules (Phase 2)' | 'Table Session' | 'Networking' | 'Core & Theme' | 'JSON Schemas' | 'Examples' | 'Tests & Tools' | 'Docs';
  resPath: string; // path in Godot res:// syntax
  content: string;
}

const f = (zipPath: string, group: SourceFile['group'], content: string): SourceFile => ({
  zipPath,
  label: zipPath.split('/').pop() || zipPath,
  group,
  resPath: 'res://' + zipPath,
  content,
});

export const SOURCE_FILES: SourceFile[] = [
  f('project.godot', 'Godot Project', projectGodot),
  f('export_presets.cfg', 'Godot Project', exportPresets),
  f('.gitignore', 'Godot Project', gitignore),
  f('README.md', 'Godot Project', readmeMd),
  f('CREDITS.md', 'Godot Project', creditsMd),
  f('ASSET_LIST.md', 'Godot Project', assetListMd),
  f('assets/asset_manifest.json', 'Godot Project', manifestJson),
  f('assets/audio/README.md', 'Godot Project', audioReadme),
  f('assets/audio/CREDITS.md', 'Godot Project', audioCredits),

  f('scenes/main_menu/main_menu.tscn', 'Main Menu Scene', mainMenuTscn),
  f('scenes/main_menu/main_menu.gd', 'Main Menu Scene', mainMenuGd),
  f('scenes/room/room.tscn', 'Room Scene', roomTscn),
  f('scenes/room/room.gd', 'Room Scene', roomGd),

  f('scripts/ui/parchment_theme.gd', 'Core & Theme', parchmentThemeGd),
  f('scripts/core/save_store.gd', 'Core & Theme', saveStoreGd),
  f('scripts/core/web_file_bridge.gd', 'Core & Theme', webFileBridgeGd),

  f('networking/net_session.gd', 'Networking', netSessionGd),
  f('networking/room_code.gd', 'Networking', roomCodeGd),
  f('networking/packet_policy.gd', 'Networking', packetPolicyGd),
  f('networking/lan_beacon.gd', 'Networking', lanBeaconGd),

  f('schemas/character.schema.json', 'JSON Schemas', schemaCharacter),
  f('schemas/map_state.schema.json', 'JSON Schemas', schemaMap),
  f('schemas/campaign_state.schema.json', 'JSON Schemas', schemaCampaign),
  f('schemas/player_projection.schema.json', 'JSON Schemas', schemaProjection),
  f('schemas/chronicle_summary.schema.json', 'JSON Schemas', schemaChronicle),
  f('schemas/transcript.schema.json', 'JSON Schemas', schemaTranscript),
  f('schemas/export_bundle.schema.json', 'JSON Schemas', schemaExport),
  f('schemas/net_message.schema.json', 'JSON Schemas', schemaNet),

  f('examples/sample_character.json', 'Examples', exChar),
  f('examples/sample_map_state.json', 'Examples', exMap),
  f('examples/sample_campaign_state.json', 'Examples', exCampaign),
  f('examples/sample_player_projection.json', 'Examples', exProj),
  f('examples/sample_export_bundle.json', 'Examples', exExp),
  f('examples/sample_chronicle_summary.json', 'Examples', exChron),
  f('examples/sample_transcript.json', 'Examples', exTrans),
  f('examples/sample_net_message.json', 'Examples', exNet),
  f('examples/godot_exported_profile.json', 'Examples', exGodotBundle),

  f('tests/test_phase1_scaffold.gd', 'Tests & Tools', testScaffoldGd),
  f('tests/test_lan_live.gd', 'Tests & Tools', testLiveGd),
  f('tools/run_live_lan_test.sh', 'Tests & Tools', runLiveSh),
  f('tools/validate_schemas.py', 'Tests & Tools', validateSchemasPy),
  f('tools/build_asset_manifest.py', 'Tests & Tools', buildManifestPy),

  f('docs/NETWORKING_AND_DATA_SCHEMA.md', 'Docs', designDocMd),
  f('docs/PHASE2_CHARACTER_VALIDATION.md', 'Docs', phase2DocMd),
  f('docs/TABLE_SESSION.md', 'Docs', tableDocMd),
  f('scripts/ui/table_session.gd', 'Table Session', tableSessionGd),
  f('scenes/table/TableSession.tscn', 'Table Session', tableSessionTscn),
  f('tests/test_table_session.gd', 'Tests & Tools', testTableGd),

  f('scripts/rules/character_validator.gd', 'Character Rules (Phase 2)', charValidatorGd),
  f('scripts/rules/rules_meta_2024.gd', 'Character Rules (Phase 2)', rulesMetaGd),
  f('scripts/net/lan_projection.gd', 'Character Rules (Phase 2)', lanProjectionGd),
  f('scripts/autoload/game_state.gd', 'Character Rules (Phase 2)', gameStateGd),
  f('scripts/autoload/save_manager.gd', 'Character Rules (Phase 2)', saveManagerGd),
  f('scripts/autoload/network_manager.gd', 'Character Rules (Phase 2)', networkManagerGd),
  f('scripts/autoload/audio_manager.gd', 'Character Rules (Phase 2)', audioManagerGd),
  f('scripts/ui/main_menu.gd', 'Character Rules (Phase 2)', uiMainMenuGd),
  f('scenes/character/character_creator.tscn', 'Character Rules (Phase 2)', creatorTscn),
  f('scenes/character/character_creator.gd', 'Character Rules (Phase 2)', creatorGd),
  f('data/rules_2024/classes_2024.json', 'Character Rules (Phase 2)', classesJson),
  f('data/rules_2024/backgrounds_2024.json', 'Character Rules (Phase 2)', backgroundsJson),
  f('data/scenarios/README.md', 'Character Rules (Phase 2)', scenariosReadme),
  f('schemas/validation_result.schema.json', 'JSON Schemas', schemaValidation),
  f('examples/sample_validation_result.json', 'Examples', exValidation),
  f('tests/test_character_validator.gd', 'Tests & Tools', testValidatorGd),
];

export const ASSET_MANIFEST = JSON.parse(manifestJson);
export const ASSET_LIST_MD = assetListMd;
export const DESIGN_DOC_MD = designDocMd;
export const README_MD = readmeMd;

export const ALL_SCHEMAS: { name: string; content: string }[] = [
  { name: 'campaign_state.schema.json', content: schemaCampaign },
  { name: 'player_projection.schema.json', content: schemaProjection },
  { name: 'map_state.schema.json', content: schemaMap },
  { name: 'character.schema.json', content: schemaCharacter },
  { name: 'chronicle_summary.schema.json', content: schemaChronicle },
  { name: 'transcript.schema.json', content: schemaTranscript },
  { name: 'export_bundle.schema.json', content: schemaExport },
  { name: 'net_message.schema.json', content: schemaNet },
  { name: 'validation_result.schema.json', content: schemaValidation },
];

export const AUDIO_SUBFOLDERS = [
  'assets/audio/ambience/', 'assets/audio/sfx/',
];
