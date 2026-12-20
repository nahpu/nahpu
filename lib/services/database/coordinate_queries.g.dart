// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'coordinate_queries.dart';

// ignore_for_file: type=lint
mixin _$CoordinateQueryMixin on DatabaseAccessor<Database> {
  Project get project => attachedDatabase.project;
  Geography get geography => attachedDatabase.geography;
  Personnel get personnel => attachedDatabase.personnel;
  Media get media => attachedDatabase.media;
  Site get site => attachedDatabase.site;
  SiteAttribute get siteAttribute => attachedDatabase.siteAttribute;
  FossilSite get fossilSite => attachedDatabase.fossilSite;
  Coordinate get coordinate => attachedDatabase.coordinate;
  CollEvent get collEvent => attachedDatabase.collEvent;
  Environment get environment => attachedDatabase.environment;
  CollPersonnel get collPersonnel => attachedDatabase.collPersonnel;
  CollMethod get collMethod => attachedDatabase.collMethod;
  Narrative get narrative => attachedDatabase.narrative;
  NarrativeMedia get narrativeMedia => attachedDatabase.narrativeMedia;
  SiteMedia get siteMedia => attachedDatabase.siteMedia;
  EventMedia get eventMedia => attachedDatabase.eventMedia;
  Taxonomy get taxonomy => attachedDatabase.taxonomy;
  Specimen get specimen => attachedDatabase.specimen;
  SpecimenMedia get specimenMedia => attachedDatabase.specimenMedia;
  AssociatedData get associatedData => attachedDatabase.associatedData;
  SpecimenAssociatedData get specimenAssociatedData =>
      attachedDatabase.specimenAssociatedData;
  SiteAssociatedData get siteAssociatedData =>
      attachedDatabase.siteAssociatedData;
  EventAssociatedData get eventAssociatedData =>
      attachedDatabase.eventAssociatedData;
  PersonnelList get personnelList => attachedDatabase.personnelList;
  MammalAttribute get mammalAttribute => attachedDatabase.mammalAttribute;
  BirdAttribute get birdAttribute => attachedDatabase.birdAttribute;
  HerpAttribute get herpAttribute => attachedDatabase.herpAttribute;
  InvertebrateAttribute get invertebrateAttribute =>
      attachedDatabase.invertebrateAttribute;
  FishAttribute get fishAttribute => attachedDatabase.fishAttribute;
  FossilAttribute get fossilAttribute => attachedDatabase.fossilAttribute;
  PreparationHistory get preparationHistory =>
      attachedDatabase.preparationHistory;
  SymbiontDetection get symbiontDetection => attachedDatabase.symbiontDetection;
  Symbiont get symbiont => attachedDatabase.symbiont;
  SpecimenPart get specimenPart => attachedDatabase.specimenPart;
  SpecimenIndividual get specimenIndividual =>
      attachedDatabase.specimenIndividual;
  SpecimenPartIndividual get specimenPartIndividual =>
      attachedDatabase.specimenPartIndividual;
  SymbiontIndividual get symbiontIndividual =>
      attachedDatabase.symbiontIndividual;
  CustomFieldDefinition get customFieldDefinition =>
      attachedDatabase.customFieldDefinition;
  CustomFieldValue get customFieldValue => attachedDatabase.customFieldValue;
  CoordinateQueryManager get managers => CoordinateQueryManager(this);
}

class CoordinateQueryManager {
  final _$CoordinateQueryMixin _db;
  CoordinateQueryManager(this._db);
  $ProjectTableManager get project =>
      $ProjectTableManager(_db.attachedDatabase, _db.project);
  $GeographyTableManager get geography =>
      $GeographyTableManager(_db.attachedDatabase, _db.geography);
  $PersonnelTableManager get personnel =>
      $PersonnelTableManager(_db.attachedDatabase, _db.personnel);
  $MediaTableManager get media =>
      $MediaTableManager(_db.attachedDatabase, _db.media);
  $SiteTableManager get site =>
      $SiteTableManager(_db.attachedDatabase, _db.site);
  $SiteAttributeTableManager get siteAttribute =>
      $SiteAttributeTableManager(_db.attachedDatabase, _db.siteAttribute);
  $FossilSiteTableManager get fossilSite =>
      $FossilSiteTableManager(_db.attachedDatabase, _db.fossilSite);
  $CoordinateTableManager get coordinate =>
      $CoordinateTableManager(_db.attachedDatabase, _db.coordinate);
  $CollEventTableManager get collEvent =>
      $CollEventTableManager(_db.attachedDatabase, _db.collEvent);
  $EnvironmentTableManager get environment =>
      $EnvironmentTableManager(_db.attachedDatabase, _db.environment);
  $CollPersonnelTableManager get collPersonnel =>
      $CollPersonnelTableManager(_db.attachedDatabase, _db.collPersonnel);
  $CollMethodTableManager get collMethod =>
      $CollMethodTableManager(_db.attachedDatabase, _db.collMethod);
  $NarrativeTableManager get narrative =>
      $NarrativeTableManager(_db.attachedDatabase, _db.narrative);
  $NarrativeMediaTableManager get narrativeMedia =>
      $NarrativeMediaTableManager(_db.attachedDatabase, _db.narrativeMedia);
  $SiteMediaTableManager get siteMedia =>
      $SiteMediaTableManager(_db.attachedDatabase, _db.siteMedia);
  $EventMediaTableManager get eventMedia =>
      $EventMediaTableManager(_db.attachedDatabase, _db.eventMedia);
  $TaxonomyTableManager get taxonomy =>
      $TaxonomyTableManager(_db.attachedDatabase, _db.taxonomy);
  $SpecimenTableManager get specimen =>
      $SpecimenTableManager(_db.attachedDatabase, _db.specimen);
  $SpecimenMediaTableManager get specimenMedia =>
      $SpecimenMediaTableManager(_db.attachedDatabase, _db.specimenMedia);
  $AssociatedDataTableManager get associatedData =>
      $AssociatedDataTableManager(_db.attachedDatabase, _db.associatedData);
  $SpecimenAssociatedDataTableManager get specimenAssociatedData =>
      $SpecimenAssociatedDataTableManager(
        _db.attachedDatabase,
        _db.specimenAssociatedData,
      );
  $SiteAssociatedDataTableManager get siteAssociatedData =>
      $SiteAssociatedDataTableManager(
        _db.attachedDatabase,
        _db.siteAssociatedData,
      );
  $EventAssociatedDataTableManager get eventAssociatedData =>
      $EventAssociatedDataTableManager(
        _db.attachedDatabase,
        _db.eventAssociatedData,
      );
  $PersonnelListTableManager get personnelList =>
      $PersonnelListTableManager(_db.attachedDatabase, _db.personnelList);
  $MammalAttributeTableManager get mammalAttribute =>
      $MammalAttributeTableManager(_db.attachedDatabase, _db.mammalAttribute);
  $BirdAttributeTableManager get birdAttribute =>
      $BirdAttributeTableManager(_db.attachedDatabase, _db.birdAttribute);
  $HerpAttributeTableManager get herpAttribute =>
      $HerpAttributeTableManager(_db.attachedDatabase, _db.herpAttribute);
  $InvertebrateAttributeTableManager get invertebrateAttribute =>
      $InvertebrateAttributeTableManager(
        _db.attachedDatabase,
        _db.invertebrateAttribute,
      );
  $FishAttributeTableManager get fishAttribute =>
      $FishAttributeTableManager(_db.attachedDatabase, _db.fishAttribute);
  $FossilAttributeTableManager get fossilAttribute =>
      $FossilAttributeTableManager(_db.attachedDatabase, _db.fossilAttribute);
  $PreparationHistoryTableManager get preparationHistory =>
      $PreparationHistoryTableManager(
        _db.attachedDatabase,
        _db.preparationHistory,
      );
  $SymbiontDetectionTableManager get symbiontDetection =>
      $SymbiontDetectionTableManager(
        _db.attachedDatabase,
        _db.symbiontDetection,
      );
  $SymbiontTableManager get symbiont =>
      $SymbiontTableManager(_db.attachedDatabase, _db.symbiont);
  $SpecimenPartTableManager get specimenPart =>
      $SpecimenPartTableManager(_db.attachedDatabase, _db.specimenPart);
  $SpecimenIndividualTableManager get specimenIndividual =>
      $SpecimenIndividualTableManager(
        _db.attachedDatabase,
        _db.specimenIndividual,
      );
  $SpecimenPartIndividualTableManager get specimenPartIndividual =>
      $SpecimenPartIndividualTableManager(
        _db.attachedDatabase,
        _db.specimenPartIndividual,
      );
  $SymbiontIndividualTableManager get symbiontIndividual =>
      $SymbiontIndividualTableManager(
        _db.attachedDatabase,
        _db.symbiontIndividual,
      );
  $CustomFieldDefinitionTableManager get customFieldDefinition =>
      $CustomFieldDefinitionTableManager(
        _db.attachedDatabase,
        _db.customFieldDefinition,
      );
  $CustomFieldValueTableManager get customFieldValue =>
      $CustomFieldValueTableManager(_db.attachedDatabase, _db.customFieldValue);
}
