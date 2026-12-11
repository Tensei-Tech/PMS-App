"""
Muddemal rules kept as settings (MuddemalConfig rows), so they change
without a code release:

- status_rules:       the status each event gives a property (a new seizure,
                      an FSL dispatch, a disposal type, the Theft list's
                      Recovered / Returned ...) and the status groups the
                      valuations and dashboards use
- category_inference: how a property copied in from a case gets its type
                      (keywords per category, in order) and which types need FSL
- case_links:         the case-form fields Muddemal reads (FSL / CA Send, the
                      destroyed dates, the CC/ST number)
- custody:            the Muddemal room and the movement that puts property in it

The values below are only the fallback when a setting is missing; the
migration 0014 saves them to the database, where they are edited. A saved
setting is merged over its default key by key (see _merge): it need only
give what it changes, and a key saved as null removes that entry.
"""
import time
from typing import Any, Dict, List

from django.db.models.signals import post_delete, post_save
from django.dispatch import receiver

DISPOSAL_ROLES = {
    'Supurdnama': 'released',
    'Released on Supurdnama': 'released',
    'Returned to Owner': 'returned',
    'Destruction': 'destroyed',
    'Destroyed as per Court Order': 'destroyed',
    'Auction': 'disposed',
    'Disposed by Public Auction': 'disposed',
    'Forfeiture': 'disposed',
    'Forfeited to State Government': 'disposed',
    'Other': 'disposed',
    'Other Disposal': 'disposed',
}

DEFAULTS: Dict[str, Any] = {
    'status_rules': {
        # Status names by role: the code asks for a role, the setting names it
        'statuses': {
            'stolen': 'Stolen – Not Recovered',
            'recovered': 'Recovered',
            'partly_recovered': 'Partially Recovered',
            'seized': 'Seized',
            'sent_to_fsl': 'Sent to FSL',
            'fsl_report_pending': 'FSL Report Pending',
            'produced_before_court': 'Produced Before Court',
            'pending_disposal': 'Pending Disposal',
            'released': 'Released on Supurdnama',
            'returned': 'Returned to Owner',
            'disposed': 'Disposed',
            'destroyed': 'Destroyed',
        },
        # Events -> the role of the status they give
        'on_new_seizure': 'seized',
        'on_new_stolen': 'stolen',
        'on_new_recovered': 'recovered',
        'on_fsl_dispatch': 'fsl_report_pending',
        'on_fsl_report_received': 'produced_before_court',
        # FSL results that send the property to court, besides those marked
        # is_positive in the setting fsl_report_statuses
        'fsl_report_received_codes': ['Received'],
        # Disposal type (code or the label the app sends, setting
        # disposal_types) -> role
        'on_disposal': DISPOSAL_ROLES,
        'on_disposal_other': 'disposed',
        # The Theft list's Recovered / Returned to Owner (status_from_form_lists)
        'recovery': {
            'returned': 'returned',
            'recovered': 'recovered',
            'partly': 'partly_recovered',
            'none': 'stolen',
            'full_extent_values': ['Total', ''],
        },
        # Groups of roles the valuations and dashboards count
        'groups': {
            'stolen': ['stolen', 'recovered', 'partly_recovered'],
            'recovered_value': ['recovered', 'returned', 'released'],
            'released_value': ['returned', 'released'],
            'closed': ['disposed', 'destroyed', 'returned'],
            'disposal_pending': ['pending_disposal', 'seized', 'produced_before_court'],
            'awaiting_owner_release': ['recovered', 'released'],
            'awaiting_court_order': ['produced_before_court'],
            # Counted in the seized value (with seized_value_categories)
            'seized_value': ['seized', 'produced_before_court', 'sent_to_fsl', 'fsl_report_pending',
                             'released', 'returned', 'pending_disposal', 'disposed', 'destroyed'],
        },
    },
    'category_inference': {
        # First rule that matches wins: by source module, by a source type
        # word, or by a keyword in the item's name / description
        'rules': [
            {'code': 'ALCOHOL', 'modules': ['prohibition'], 'keywords': [
                'liquor', 'alcohol', 'beer', 'whisky', 'wine', 'desi daru', 'country liquor', 'foreign liquor',
                'मद्य', 'दारू', 'हातभट्टी', 'देशी दारू', 'विदेशी दारू', 'bottles', 'बाटल्या']},
            {'code': 'GAMBLING', 'modules': ['gambling'], 'keywords': [
                'gambling', 'playing card', 'playing cards', 'patte', 'dice', 'tokens', 'chart', 'matka',
                'वर्ली मटका', 'जुगार', 'पत्त्यांचा', 'जुगाराचे साहित्य', 'board'],
             # Cash at a gambling raid is cash
             'unless': {'code': 'CASH', 'keywords': ['cash', 'currency', 'rupees', 'रोख', 'रक्कम', 'amount']}},
            {'code': 'NARCOTIC', 'modules': ['ndps'], 'keywords': [
                'ganja', 'charas', 'opium', 'heroin', 'mephedrone', 'md', 'narcotic', 'drugs', 'cocaine',
                ' गांजा', 'चरस', 'अफीम', 'ब्राऊन शुगर', 'सायकोट्रॉपिक']},
            {'code': 'FIREARM', 'keywords': [
                'pistol', 'revolver', 'gun', 'rifle', 'bullet', 'cartridge', 'firearm', 'katta',
                'देशी कट्टा', 'पिस्तूल', 'रिव्हॉल्व्हर', 'बंदूक', 'जिवंत काडतुसे']},
            {'code': 'WEAPON', 'keywords': [
                'weapon', 'sword', 'knife', 'dagger', 'gupti', 'talwar', 'chaku', 'iron rod', 'koyta',
                'चाकू', 'तलवार', 'गुप्ती', 'कोयता', 'लोखंडी रॉड', 'शस्त्र']},
            {'code': 'EXPLOSIVE', 'keywords': [
                'explosive', 'detonator', 'gelatin', 'rdx', 'bomb', 'स्फोटक', 'जिलेटिन कांड्या', 'डेटोनेटर']},
            {'code': 'CASH', 'keywords': ['cash', 'currency', 'rupees', 'inr', 'notes', 'रोख', 'रक्कम', 'भारतीय चलन']},
            {'code': 'COUNTERFEIT_CURRENCY', 'keywords': [
                'counterfeit', 'fake currency', 'fake note', 'ficn', 'बनावट नोटा']},
            {'code': 'GOLD_SILVER', 'keywords': [
                'gold', 'silver', 'soya', 'soona', 'chandi', 'bullion', 'सोने', 'चांदी', 'तळे', 'तोळे']},
            {'code': 'JEWELLERY', 'keywords': [
                'jewel', 'ring', 'necklace', 'chain', 'bangle', 'mangalsutra', 'earring',
                'दागिने', 'अंगठी', 'मंगळसूत्र', 'हार', 'बांगड्या']},
            {'code': 'VEHICLE', 'modules': ['two_four_wheeler'], 'keywords': [
                'car', 'bike', 'motorcycle', 'scooter', 'vehicle', 'truck', 'auto', 'tempo', 'chassis',
                'वाहन', 'गाडी', 'मोटारसायकल', 'स्कूटर', 'चारचाकी', 'दुचाकी']},
            {'code': 'ELECTRONIC', 'keywords': [
                'mobile', 'phone', 'smartphone', 'laptop', 'computer', 'dvr', 'sim', 'tablet',
                'मोबाईल', 'स्मार्टफोन', 'लॅपटॉप', 'संगणक', 'सिम कार्ड']},
            {'code': 'CYBER_DIGITAL_EVIDENCE', 'keywords': [
                'hard disk', 'pen drive', 'pendrive', 'server', 'cctv', 'digital evidence', 'व्हिडिओ रेकॉर्डर']},
            {'code': 'BIOLOGICAL_SAMPLE', 'keywords': [
                'blood', 'viscera', 'sample', 'swab', 'dna', 'व्हिसेरा', 'रक्ताचे नमुने', 'शवविच्छेदन']},
            {'code': 'WILDLIFE_FOREST', 'keywords': [
                'wildlife', 'forest', 'skin', 'horn', 'sand', 'चंदन', 'वाळू', 'वन्यजीव', 'कातडे']},
            {'code': 'DOCUMENTS', 'keywords': [
                'stamp', 'stamp paper', 'deed', 'forged', 'document', 'passport', 'कागदपत्रे', 'स्टॅम्प']},
            {'code': 'RECOVERED_STOLEN_PROPERTY', 'source_types': ['recovered'], 'keywords': ['जप्त']},
            {'code': 'STOLEN_PROPERTY', 'source_types': ['stolen', 'theft'], 'keywords': ['चोरी']},
        ],
        'default': 'SEIZED_PROPERTY',
        # Types copied in from a case that need FSL examination
        'fsl_required_categories': ['ALCOHOL', 'NARCOTIC', 'FIREARM', 'BIOLOGICAL_SAMPLE', 'CYBER_DIGITAL_EVIDENCE'],
        # Source modules whose seizures always need FSL
        'fsl_required_modules': ['prohibition', 'ndps'],
        # Types counted as stolen in the app's value cards
        'stolen_categories': ['STOLEN_PROPERTY'],
        # Types the valuations count as stolen / as seized
        'stolen_value_categories': ['STOLEN_PROPERTY', 'RECOVERED_STOLEN_PROPERTY'],
        'seized_value_categories': [
            'SEIZED_PROPERTY', 'WEAPON', 'VEHICLE', 'ALCOHOL', 'NARCOTIC', 'GAMBLING', 'CASH', 'GOLD_SILVER',
            'ELECTRONIC', 'DOCUMENTS', 'BIOLOGICAL_SAMPLE', 'VISCERA', 'CHEMICAL_SAMPLE', 'FOOD_DRUG_SAMPLE',
            'FSL_SAMPLE', 'COURT_MUDDEMAL', 'UNCLAIMED_PROPERTY', 'OTHER'],
        'recovered_category': 'RECOVERED_STOLEN_PROPERTY',
        'seized_category': 'SEIZED_PROPERTY',
        'stolen_untyped_category': 'STOLEN_PROPERTY',
    },
    'case_links': {
        # "FSL / CA Send" tick: a case with Yes on any row was sent
        'fsl_ca_sent_fields': ['case_fsl_ca_sent'],
        'yes_values': ['yes', 'true', '1'],
        # Destroyed dates (e.g. Prohibition's "Homemade Liquor: Destroyed Date")
        'destroyed_date_field_suffixes': ['_destroyed_date'],
        # A case with a CC/ST number under these keys is filed in court;
        # empty: the keys the case status uses (apps/cases/constants.py)
        'cc_st_keys': [],
        'cc_st_sections': ['court'],
        # Crime-form seizures are labelled with this source module
        'crime_source_module': 'theft',
    },
    # The Pending tab's table: rows in order, each property in the first row
    # it fits (a case_destroyed row before the others). A row counts its
    # statuses (roles of status_rules) plus held property that fits any of
    # its flags: case_in_court, case_fsl_ca_not_sent, case_destroyed,
    # otherwise (in none of the rows before it).
    'pending_table': [
        {'key': 'not_returned', 'label': 'Not returned to owner',
         'status_roles': ['recovered', 'partly_recovered']},
        {'key': 'court_order', 'label': 'Court order pending',
         'status_roles': ['produced_before_court', 'pending_disposal'], 'case_in_court': True},
        {'key': 'fsl_report', 'label': 'FSL report pending',
         'status_roles': ['sent_to_fsl', 'fsl_report_pending'], 'case_fsl_ca_not_sent': True},
        {'key': 'destroyed', 'label': 'Destroyed',
         'status_roles': ['destroyed'], 'case_destroyed': True, 'otherwise': True},
    ],
    # Where each module keeps its property in the case JSON (extra_fields),
    # read by auto-fetch. A reader takes the first of its paths that is set
    # (a list of items or one object; '.' is extra_fields itself) and makes
    # one property per output. Values: 'keys' of the item, else of the
    # 'case' record, else 'default'; type 'money' / 'quantity' parses a
    # number, 'max' cuts the text. Templates use {value}, {index}, {case_id}.
    # category: 'role:<role>', 'code:<CODE>' or 'infer:<source type>';
    # status: an event of status_rules; either may be {'if': flag, 'then',
    # 'else'}. fsl: 'none', 'category' or 'category_module'.
    'case_readers': [
        {'id': 'stolen_list', 'paths': ['stolenProperties', 'stolen_properties'], 'shape': 'list',
         'values': {
             'desc': {'keys': ['description', 'desc', 'property'], 'default': 'Stolen Property'},
             'value': {'keys': ['estValue', 'value', 'estimated_value'], 'type': 'money'},
             'from': {'keys': ['from', 'stolen_from'], 'case': ['complainant']},
             'qty': {'keys': ['quantity'], 'default': '1', 'type': 'quantity'},
         },
         'flags': {'recovered': {'keys': ['recovered'], 'yes': ['yes', 'true', '1']}},
         'outputs': [{
             'require': 'desc', 'source_id': 'stolen_prop_{index}',
             'source_module': 'case_crime', 'source_table': 'CaseRecord.extra_fields.stolenProperties',
             'raw_source': 'Case JSON (stolenProperties)',
             'title': '{desc}', 'title_max': 50, 'description': '{desc}',
             'seized_from': 'from', 'owner': {'case': ['complainant'], 'value': 'from'},
             'quantity': 'qty', 'unit': 'Numbers', 'value': 'value', 'unit_value': 'per_quantity',
             'category': {'if': 'recovered', 'then': 'role:recovered', 'else': 'infer:stolen'},
             'status': {'if': 'recovered', 'then': 'on_new_recovered', 'else': 'on_new_stolen'},
             'fsl': 'none'}]},
        {'id': 'stolen_single', 'paths': ['stolenProperty', 'stolen_property'], 'shape': 'object',
         'unless_paths': ['stolenProperties', 'stolen_properties'],
         'values': {
             'desc': {'keys': ['description', 'property'], 'default': 'Stolen Property'},
             'value': {'keys': ['estValue', 'value'], 'type': 'money'},
             'from': {'keys': ['from'], 'case': ['complainant']},
         },
         'flags': {'recovered': {'keys': ['recovered'], 'yes': ['yes', 'true', '1']}},
         'outputs': [{
             'require': 'desc', 'source_id': 'stolen_prop_single',
             'source_module': 'case_crime', 'source_table': 'CaseRecord.extra_fields.stolenProperty',
             'raw_source': 'Case JSON (stolenProperty single)',
             'title': '{desc}', 'title_max': 50, 'description': '{desc}',
             'seized_from': 'from', 'owner': {'case': ['complainant'], 'value': 'from'},
             'unit': 'Numbers', 'value': 'value',
             'category': {'if': 'recovered', 'then': 'role:recovered', 'else': 'role:stolen_untyped'},
             'status': {'if': 'recovered', 'then': 'on_new_recovered', 'else': 'on_new_stolen'},
             'fsl': 'none'}]},
        {'id': 'recovered_list', 'paths': ['recoveredProperties', 'recovered_properties'], 'shape': 'list',
         'values': {
             'desc': {'keys': ['description', 'desc', 'property'], 'default': 'Recovered Property'},
             'value': {'keys': ['value', 'estValue'], 'type': 'money'},
             'from': {'keys': ['seized_from', 'from']},
         },
         'outputs': [{
             'require': 'desc', 'source_id': 'recovered_prop_{index}',
             'source_module': 'case', 'source_table': 'CaseRecord.extra_fields.recoveredProperties',
             'raw_source': 'Case JSON (recoveredProperties)',
             'title': '{desc}', 'title_max': 50, 'description': '{desc}',
             'seized_from': 'from', 'owner': {'case': ['complainant']},
             'unit': 'Numbers', 'value': 'value',
             'category': 'role:recovered', 'status': 'on_new_recovered', 'fsl': 'none'}]},
        {'id': 'vehicle', 'paths': ['two_four_wheeler', 'vehicle_details', 'vehicleStolen'], 'shape': 'object',
         'require_any': ['reg_number', 'registration_number', 'vehNo', 'make', 'model'],
         'values': {
             'reg': {'keys': ['reg_number', 'registration_number', 'vehNo']},
             'reg_text': {'keys': ['reg_number', 'registration_number', 'vehNo'], 'default': 'N/A'},
             'reg_id': {'keys': ['reg_number', 'registration_number', 'vehNo'], 'default': '0'},
             'make': {'keys': ['make', 'company']},
             'model': {'keys': ['model']},
             'value': {'keys': ['value', 'estimated_value'], 'type': 'money'},
             'driver': {'keys': ['driver', 'owner']},
             'owner': {'keys': ['owner'], 'case': ['complainant']},
         },
         'flags': {'seized': {'keys': ['seized']}},
         'outputs': [{
             'source_id': 'vehicle_{reg_id}',
             'source_module': 'two_four_wheeler', 'source_display': 'Two / Four Wheeler',
             'source_table': 'CaseRecord.extra_fields.vehicle_details', 'raw_source': 'Case JSON (vehicle_details)',
             'title': 'Vehicle: {make} {model} Reg: {reg_text}', 'title_max': 50,
             'description': 'Vehicle: {make} {model} Reg: {reg_text}',
             'seized_from': 'driver', 'owner': {'value': 'owner'},
             'unit': 'Numbers', 'value': 'value',
             'category': 'code:VEHICLE',
             'status': {'if': 'seized', 'then': 'on_new_seizure', 'else': 'on_new_stolen'},
             'fsl': 'none'}]},
        {'id': 'gambling', 'paths': ['gambling_details', 'gambling'], 'shape': 'object',
         'require_any': ['cash_amount', 'cash', 'total_cash', 'articles', 'board'],
         'values': {
             'cash': {'keys': ['cash_amount', 'cash', 'total_cash'], 'type': 'money'},
             'articles': {'keys': ['articles', 'gambling_articles', 'board']},
             'articles_short': {'keys': ['articles', 'gambling_articles', 'board'], 'max': 40},
             'accused': {'case': ['accused']},
         },
         'outputs': [
             {'require': 'cash', 'source_id': 'gambling_cash_seizure', 'signature': 'gambling cash {cash}',
              'source_module': 'gambling', 'source_display': 'Gambling',
              'source_table': 'CaseRecord.extra_fields.gambling_details', 'raw_source': 'Case JSON (gambling_details)',
              'title': 'Gambling Seized Cash ₹{cash}', 'description': 'Seized Cash from gambling raid: ₹{cash}',
              'seized_from': 'accused', 'unit': 'Numbers', 'value': 'cash',
              'category': 'code:CASH', 'status': 'on_new_seizure', 'fsl': 'none'},
             {'require': 'articles', 'source_id': 'gambling_articles_seizure', 'signature': '{articles}',
              'source_module': 'gambling', 'source_display': 'Gambling',
              'source_table': 'CaseRecord.extra_fields.gambling_details', 'raw_source': 'Case JSON (gambling_details)',
              'title': 'Gambling Articles: {articles_short}', 'description': 'Gambling Articles seized: {articles}',
              'seized_from': 'accused', 'unit': 'Numbers',
              'category': 'code:GAMBLING', 'status': 'on_new_seizure', 'fsl': 'none'}]},
        {'id': 'prohibition', 'paths': ['prohibition_details', 'prohibition'], 'shape': 'object',
         'require_any': ['liquor_type', 'type', 'bottles', 'quantity', 'value'],
         'values': {
             'type': {'keys': ['liquor_type', 'type'], 'default': 'Country Liquor'},
             'bottles': {'keys': ['bottles', 'quantity']},
             'qty': {'keys': ['bottles', 'quantity'], 'type': 'quantity'},
             'value': {'keys': ['value', 'total_value'], 'type': 'money'},
             'accused': {'case': ['accused']},
         },
         'outputs': [{
             'source_id': 'prohibition_liquor_seizure',
             'source_module': 'prohibition', 'source_display': 'Prohibition',
             'source_table': 'CaseRecord.extra_fields.prohibition_details',
             'raw_source': 'Case JSON (prohibition_details)',
             'title': 'Prohibition Liquor: {type}', 'description': 'Seized Liquor: {type} {bottles} bottles',
             'seized_from': 'accused', 'quantity': 'qty', 'unit': 'Bottles', 'value': 'value',
             'category': 'code:ALCOHOL', 'status': 'on_new_seizure', 'fsl': 'category_module'}]},
        {'id': 'ndps', 'paths': ['ndps_details', 'ndps'], 'shape': 'object',
         'require_any': ['substance', 'drug_name', 'weight_grams', 'value'],
         'values': {
             'substance': {'keys': ['substance', 'drug_name'], 'default': 'Narcotic Substance'},
             'grams': {'keys': ['weight_grams', 'quantity']},
             'qty': {'keys': ['weight_grams', 'quantity'], 'type': 'quantity'},
             'value': {'keys': ['value', 'market_value'], 'type': 'money'},
             'accused': {'case': ['accused']},
         },
         'outputs': [{
             'source_id': 'ndps_substance_seizure', 'source_module': 'ndps', 'source_display': 'NDPS',
             'source_table': 'CaseRecord.extra_fields.ndps_details', 'raw_source': 'Case JSON (ndps_details)',
             'title': 'NDPS: {substance}', 'description': 'Seized Narcotic: {substance} ({grams} grams)',
             'seized_from': 'accused', 'quantity': 'qty', 'unit': 'Grams', 'value': 'value',
             'category': 'code:NARCOTIC', 'status': 'on_new_seizure', 'fsl': 'category_module'}]},
        {'id': 'json_seizures', 'paths': ['seizures', 'seizure_records', 'commonForm.seizures'], 'shape': 'list',
         'values': {
             'desc': {'keys': ['description', 'desc', 'object_name', 'property']},
             'from': {'keys': ['name', 'fromWhom', 'from']},
         },
         'outputs': [{
             'require': 'desc', 'source_id': 'extra_seizure_{index}',
             'source_module': 'case', 'source_table': 'CaseRecord.extra_fields.seizures',
             'raw_source': 'Case JSON (seizures)',
             'title': '{desc}', 'title_max': 50, 'description': '{desc}',
             'seized_from': 'from', 'owner': {'case': ['complainant']}, 'unit': 'Numbers',
             'category': 'infer:seizure', 'status': 'on_new_seizure', 'fsl': 'category'}]},
        {'id': 'direct_seizure', 'paths': ['.'], 'shape': 'object',
         'values': {
             'desc': {'keys': ['seizure_description', 'object_name']},
             'name': {'keys': ['object_name', 'seizure_description'], 'max': 50},
             'person': {'keys': ['seizure_person_name'], 'case': ['accused']},
         },
         'outputs': [{
             'require': 'desc', 'source_id': 'direct_seizure_{case_id}',
             'source_module': 'case', 'source_table': 'CaseRecord.extra_fields.seizure_description',
             'raw_source': 'Case JSON (seizure_description)',
             'title': '{name}', 'description': '{desc}',
             'seized_from': 'person', 'owner': {'case': ['complainant']}, 'unit': 'Numbers',
             'category': 'infer:seizure', 'status': 'on_new_seizure', 'fsl': 'category'}]},
    ],
    # Which source module a case's property comes from: the first rule whose
    # module key matches the case's, or one of whose words is in its sub
    # category / crime category. {sub} is the case's sub category.
    'source_modules': {
        'rules': [
            {'code': 'prohibition', 'display': 'Prohibition', 'module_keys': ['prohibition'], 'words': ['prohibition']},
            {'code': 'gambling', 'display': 'Gambling', 'module_keys': ['gambling'], 'words': ['gambling', 'जुगार']},
            {'code': 'ndps', 'display': 'NDPS (Narcotics)', 'module_keys': ['ndps'], 'words': ['ndps', 'narcotic']},
            {'code': 'two_four_wheeler', 'display': 'Two / Four Wheeler',
             'module_keys': ['two_four_wheeler', 'two_wheeler'], 'words': ['wheeler', 'वाहन']},
            {'code': 'theft', 'display': 'Crime (Theft / Burglary)', 'display_with_sub': 'Crime ({sub})',
             'module_keys': ['theft', 'hbt', 'robbery', 'dacoity', 'chain_snatching', 'sand_theft'],
             'words': ['theft', 'burglary', 'hbt', 'robbery', 'dacoity', 'चोरी']},
            {'code': 'weapons', 'display': 'Arms Act / Weapons', 'module_keys': ['weapons', 'arms_act'],
             'words': ['arms', 'weapon']},
            {'code': 'crime', 'display': 'Crime (Form I to V)', 'display_with_sub': 'Crime ({sub})',
             'module_keys': ['form_1_5', 'form_iv', 'form_i_v', '1_to_5']},
            {'code': 'form_6', 'display': 'Form VI (Special Acts)', 'display_with_sub': 'Form VI ({sub})',
             'module_keys': ['form_6', 'form_vi', 'part_6']},
        ],
    },
    # The icon of each property type on the Analytics page (names the app
    # knows: see _iconNames in muddemal_main_screen.dart)
    'category_icons': {
        'VEHICLE': 'directions_car_rounded', 'STOLEN_PROPERTY': 'report_gmailerrorred_rounded',
        'RECOVERED_STOLEN_PROPERTY': 'assignment_turned_in_outlined', 'SEIZED_PROPERTY': 'inventory_2_outlined',
        'WEAPON': 'gpp_maybe_outlined', 'ALCOHOL': 'local_bar_outlined', 'NARCOTIC': 'medication_outlined',
        'GAMBLING': 'casino_outlined', 'ELECTRONIC': 'devices_other_outlined', 'CASH': 'payments_outlined',
        'GOLD_SILVER': 'diamond_outlined', 'DOCUMENTS': 'description_outlined',
        'BIOLOGICAL_SAMPLE': 'science_outlined', 'VISCERA': 'science_outlined',
        'CHEMICAL_SAMPLE': 'science_outlined', 'FOOD_DRUG_SAMPLE': 'science_outlined',
        'FSL_SAMPLE': 'science_outlined', 'COURT_MUDDEMAL': 'gavel_rounded',
        'UNCLAIMED_PROPERTY': 'help_outline_rounded',
    },
    # The Analytics page's dashboards
    'analytics': {
        # Named category summaries the seized dashboard returns
        'seized_cards': {
            'vehicles_seized': 'VEHICLE', 'weapons_seized': 'WEAPON', 'mobile_electronic_devices': 'ELECTRONIC',
            'alcohol_prohibition_property': 'ALCOHOL', 'gambling_property': 'GAMBLING', 'cash_currency': 'CASH',
            'gold_silver_jewellery': 'GOLD_SILVER', 'narcotic_contraband': 'NARCOTIC',
            'biological_samples': 'BIOLOGICAL_SAMPLE', 'viscera_samples': 'VISCERA', 'fsl_samples': 'FSL_SAMPLE',
            'chemical_samples': 'CHEMICAL_SAMPLE', 'food_drug_samples': 'FOOD_DRUG_SAMPLE', 'documents': 'DOCUMENTS',
            'court_muddemal': 'COURT_MUDDEMAL', 'unclaimed_unknown_property': 'UNCLAIMED_PROPERTY',
            'other_property': 'OTHER',
        },
        # Extra counts of the pending dashboard: name -> property types and status group
        'pending_counts': {
            'vehicles_pending_disposal_count': {'categories': ['VEHICLE'], 'status_group': 'disposal_pending'},
        },
        # "Pending more than N days" counts (long_pending_over_N_days)
        'long_pending_days': [30, 90, 180],
        # Section C's cards: label, the count it shows, colour (warning,
        # purple, danger, navy, success or a #hex)
        'pending_cards': [
            {'label': 'FSL Send Pending', 'value': 'fsl_send_pending_count', 'color': 'warning'},
            {'label': 'FSL Report Pending', 'value': 'fsl_report_pending_count', 'color': 'purple'},
            {'label': 'Disposal Pending', 'value': 'disposal_pending_count', 'color': 'danger'},
            {'label': 'Vehicles Pending', 'value': 'vehicles_pending_disposal_count', 'color': 'navy'},
            {'label': 'Pending > 30 Days', 'value': 'long_pending_over_30_days', 'color': 'danger'},
        ],
    },
    # Screen text to show in place of the app's own: {"Analytics & Reports": "..."}
    'screen_text': {},
    # Who does not get the Add Property button: 'supervisor', 'cp_level', 'sp_level'
    'access': {
        'add_property_hidden_for': ['supervisor', 'cp_level', 'sp_level'],
    },
    'custody': {
        'room': 'Muddemal Room (मालखाना)',
        # Text that marks a custody location as the Muddemal room
        'room_markers': ['Muddemal Room', 'मालखाना'],
        'inward_movement_type': 'Muddemal Room In',
        'inward_remarks': 'Initial property registration and deposit in Muddemal Room',
    },
}

_TTL_SECONDS = 30
_cache: Dict[str, tuple] = {}


def _merge(default: Any, saved: Any) -> Any:
    """[saved] over [default]: objects merge key by key, at every level, so a
    setting may give only what it changes; a key saved as null is removed;
    anything else (lists, text, numbers) replaces the default."""
    if not (isinstance(default, dict) and isinstance(saved, dict)):
        return saved
    merged = dict(default)
    for k, v in saved.items():
        if v is None:
            merged.pop(k, None)
        else:
            merged[k] = _merge(default.get(k), v)
    return merged


def get_setting(key: str) -> Any:
    """The setting [key]: its saved value merged over the default (see
    _merge), or the default when none is saved."""
    hit = _cache.get(key)
    if hit and time.monotonic() - hit[1] < _TTL_SECONDS:
        return hit[0]
    default = DEFAULTS.get(key)
    value = default
    try:
        from apps.muddemal.models import MuddemalConfig
        row = MuddemalConfig.objects.filter(config_key=key).first()
        saved = row.config_value if row else None
        if saved is not None:
            value = _merge(default, saved)
    except Exception:
        value = default
    _cache[key] = (value, time.monotonic())
    return value


def clear_cache() -> None:
    _cache.clear()


def status(role: str) -> str:
    """The status name of a role, e.g. status('seized') -> 'Seized'."""
    rules = get_setting('status_rules')
    names = {**DEFAULTS['status_rules']['statuses'], **(rules.get('statuses') or {})}
    return names.get(role, role)


def status_for(event: str) -> str:
    """The status an event gives, e.g. status_for('on_fsl_dispatch')."""
    rules = get_setting('status_rules')
    return status(rules.get(event) or DEFAULTS['status_rules'][event])


def status_group(name: str) -> List[str]:
    """The status names of a group of roles, e.g. status_group('closed')."""
    rules = get_setting('status_rules')
    groups = {**DEFAULTS['status_rules']['groups'], **(rules.get('groups') or {})}
    return [status(r) for r in groups.get(name, [])]


def disposal_status(disposal_type: str) -> str:
    """The status a disposal gives, by its code or label (case ignored)."""
    rules = get_setting('status_rules')
    mapping = {str(k).strip().lower(): v for k, v in (rules.get('on_disposal') or {}).items()}
    role = mapping.get(str(disposal_type or '').strip().lower()) or rules.get('on_disposal_other') or 'disposed'
    return status(role)


def fsl_report_received(result: str) -> bool:
    """Whether an FSL result sends the property on to court: marked
    is_positive in the setting fsl_report_statuses, or listed in
    status_rules.fsl_report_received_codes."""
    codes = set(get_setting('status_rules').get('fsl_report_received_codes') or [])
    from apps.muddemal.models import MuddemalConfig
    row = MuddemalConfig.objects.filter(config_key='fsl_report_statuses').first()
    for e in (row.config_value if row and isinstance(row.config_value, list) else []):
        if isinstance(e, dict) and e.get('is_positive'):
            codes.add(str(e.get('code')))
    return result in codes


@receiver([post_save, post_delete], sender='muddemal.MuddemalConfig')
def _setting_changed(**kwargs):
    clear_cache()
