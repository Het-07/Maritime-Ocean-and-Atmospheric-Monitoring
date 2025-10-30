-- Enable postgres_fdw extension for foreign data access
CREATE EXTENSION IF NOT EXISTS postgres_fdw;

-- Define connection to the worker database
CREATE SERVER worker_server
  FOREIGN DATA WRAPPER postgres_fdw
  OPTIONS (host '10.142.0.2', port '5432', dbname 'g2-workderdb');

-- Create user mapping to authenticate FDW access
CREATE USER MAPPING FOR CURRENT_USER
  SERVER worker_server
  OPTIONS (user 'postgres', password '123456');

DROP SERVER IF EXISTS worker_server CASCADE; 

-- ===========================================================================
-- Table: GeographicalRegion
-- Description: Region metadata such as name, time zone, proximity and depth
-- Fragmentation Type: Replicated (Exists on both Master and Worker)
-- ===========================================================================

CREATE TABLE GeographicalRegion (
    Region_ID VARCHAR(10) PRIMARY KEY,
    Region_Name VARCHAR(100) NOT NULL UNIQUE,
    Time_Zone VARCHAR(50) NOT NULL,
    Proximity_to_Shore VARCHAR(50),
    Depth DECIMAL(10,2) CHECK (Depth >= 0)
);

-- ===========================================================================
-- Table: Location
-- Description: Stores geospatial coordinates (lat/lon) tagged by region
-- Fragmentation Type: Horizontal on Region_ID prefix
-- - Master: Region_ID starts with 'USC' (central)
-- - Worker: Region_ID starts with 'USE' (east)
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE Location (
    Location_ID VARCHAR(50) PRIMARY KEY,
    Latitude DECIMAL(9,6) NOT NULL CHECK (Latitude BETWEEN -90 AND 90),
    Longitude DECIMAL(9,6) NOT NULL CHECK (Longitude BETWEEN -180 AND 180),
    Region_ID VARCHAR(10) NOT NULL,
	Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Local Partition (Master DB only) for central regions (USC*)
CREATE TABLE Location_master 
	PARTITION OF Location
    FOR VALUES IN ('USC');

-- Foreign Table (from Worker DB) for eastern regions (USE*)
CREATE FOREIGN TABLE Location_worker (
    Location_ID VARCHAR(50),
    Latitude DECIMAL(9,6),
    Longitude DECIMAL(9,6),
    Region_ID VARCHAR(10),
	Region_Prefix VARCHAR(3)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'location');

-- Attach the foreign table as a partition in the master
ALTER TABLE Location
    ATTACH PARTITION Location_worker
    FOR VALUES IN ('USE'); 

-- ===========================================================================
-- Table: Sensor (Horizontally Fragmented by Installation Date)
-- Description: Holds sensor metadata and operational status
-- Fragmentation:
--   - Master DB: Installed_At < '2023-01-01'
--   - Worker DB: Installed_At >= '2023-01-01'
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE Sensor (
    Sensor_ID VARCHAR(50) PRIMARY KEY,
    Sensor_Type VARCHAR(30) NOT NULL,
    Status VARCHAR(20),
    Installed_At TIMESTAMP NOT NULL,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10),
    Location_ID VARCHAR(50)
) PARTITION BY RANGE (Installed_At);

-- Master Partition (sensors installed before 2023)
CREATE TABLE Sensor_master PARTITION OF Sensor
    FOR VALUES FROM (MINVALUE) TO ('2023-01-01');

-- Foreign Table pointing to Worker DB
CREATE FOREIGN TABLE Sensor_worker (
    Sensor_ID VARCHAR(50),
    Sensor_Type VARCHAR(30),
    Status VARCHAR(20),
    Installed_At TIMESTAMP,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10),
    Location_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'sensor');

-- Attach foreign partition for sensors installed in 2023 or later
ALTER TABLE Sensor
    ATTACH PARTITION Sensor_worker
    FOR VALUES FROM ('2023-01-01') TO (MAXVALUE);

-- ============================================================================
-- Table: SensorReadings (Horizontally Fragmented by Recorded_At year)
-- Description: Stores sensor value readings with timestamps
-- Master DB stores readings recorded **before 2023**
-- ============================================================================

-- Parent Partitioned Table
CREATE TABLE SensorReadings (
    Reading_ID VARCHAR(50) PRIMARY KEY,
    Sensor_ID VARCHAR(50) NOT NULL,
    Value DECIMAL(10,2) NOT NULL,
    Recorded_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
) PARTITION BY RANGE (Recorded_At);

-- Master Partition: Readings before Jan 1, 2023
CREATE TABLE SensorReadings_master PARTITION OF SensorReadings
    FOR VALUES FROM ('1900-01-01') TO ('2023-01-01');

-- Foreign Table: Worker readings recorded from Jan 1, 2023 onward
CREATE FOREIGN TABLE SensorReadings_worker (
    Reading_ID VARCHAR(50),
    Sensor_ID VARCHAR(50),
    Value DECIMAL(10,2),
    Recorded_At TIMESTAMP,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'sensorreadings');

-- Attach foreign partition
ALTER TABLE SensorReadings
    ATTACH PARTITION SensorReadings_worker
    FOR VALUES FROM ('2023-01-01') TO ('2100-01-01');

-- ============================================================================
-- Table: WeatherStation (Horizontally Fragmented on Region_ID Prefix)
-- Description: Stores metadata about weather monitoring stations
-- Fragmentation Logic:
--   - Master DB stores records where Region_ID starts with 'USC'
--   - Worker DB stores records where Region_ID starts with 'USE'
-- ============================================================================

-- Parent Partitioned Table
CREATE TABLE WeatherStation (
    Station_ID VARCHAR(50) PRIMARY KEY,
    Location VARCHAR(100) NOT NULL,
    Installed_At TIMESTAMP NOT NULL,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Local Partition for USC-prefixed regions (Master DB)
CREATE TABLE WeatherStation_master PARTITION OF WeatherStation
    FOR VALUES IN ('USC');

-- Foreign Table for USE-prefixed regions (from Worker DB)
CREATE FOREIGN TABLE WeatherStation_worker (
    Station_ID VARCHAR(50),
    Location VARCHAR(100),
    Installed_At TIMESTAMP,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'weatherstation');

-- Attach Worker Partition
ALTER TABLE WeatherStation
    ATTACH PARTITION WeatherStation_worker
    FOR VALUES IN ('USE');

-- ============================================================================
-- Table: AtmosphericConditions (Horizontally Fragmented by Region_ID Prefix)
-- Description: Captures basic temperature, humidity, and pressure readings
-- ============================================================================

-- Parent Partitioned Table
CREATE TABLE AtmosphericConditions (
    Condition_ID VARCHAR(50) PRIMARY KEY,
    Temperature DECIMAL(5,2) NOT NULL,
    Humidity DECIMAL(5,2) NOT NULL,
    Pressure DECIMAL(7,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Master Partition (USC%)
CREATE TABLE AtmosphericConditions_master PARTITION OF AtmosphericConditions
    FOR VALUES IN ('USC');

-- Foreign Table from Worker
CREATE FOREIGN TABLE AtmosphericConditions_worker (
    Condition_ID VARCHAR(50),
    Temperature DECIMAL(5,2),
    Humidity DECIMAL(5,2),
    Pressure DECIMAL(7,2),
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'atmosphericconditions');

-- Attach Worker Partition
ALTER TABLE AtmosphericConditions
    ATTACH PARTITION AtmosphericConditions_worker
    FOR VALUES IN ('USE');

-- ============================================================================
-- Table: HistoricalAtmosphericData (Horizontally Fragmented via Region_ID)
-- ============================================================================

-- Parent Table
CREATE TABLE HistoricalAtmosphericData (
    Historical_ID VARCHAR(50) PRIMARY KEY,
    Time_Period_Start TIMESTAMP NOT NULL,
    Time_Period_End TIMESTAMP NOT NULL,
    Condition_ID VARCHAR(50)
) PARTITION BY RANGE (Time_Period_Start);

-- Master Partition (Before 2023)
CREATE TABLE HistoricalAtmosphericData_master 
PARTITION OF HistoricalAtmosphericData
FOR VALUES FROM ('2000-01-01') TO ('2023-01-01');

-- Foreign Table from WorkerDB
CREATE FOREIGN TABLE HistoricalAtmosphericData_worker (
    Historical_ID VARCHAR(50),
    Time_Period_Start TIMESTAMP,
    Time_Period_End TIMESTAMP,
    Condition_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'historicalatmosphericdata');

-- Attach Worker Partition (2023 and beyond)
ALTER TABLE HistoricalAtmosphericData
    ATTACH PARTITION HistoricalAtmosphericData_worker
    FOR VALUES FROM ('2023-01-01') TO ('2100-01-01');

-- ============================================================================
-- Table: AtmosphericAverages (Horizontally Fragmented via Region_ID)
-- ============================================================================

-- Parent Table
CREATE TABLE AtmosphericAverages (
    Avg_ID VARCHAR(50) PRIMARY KEY,
    Avg_Wind_Speed DECIMAL(10,2) NOT NULL,
    Avg_Temperature DECIMAL(10,2) NOT NULL,
    Avg_Humidity DECIMAL(5,2) NOT NULL,
    HistoricalAtmosphere_ID VARCHAR(50),
    Region_ID VARCHAR(10) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Master Partition
CREATE TABLE AtmosphericAverages_master PARTITION OF AtmosphericAverages
    FOR VALUES IN ('USC');

-- Foreign Table
CREATE FOREIGN TABLE AtmosphericAverages_worker (
    Avg_ID VARCHAR(50),
    Avg_Wind_Speed DECIMAL(10,2),
    Avg_Temperature DECIMAL(10,2),
    Avg_Humidity DECIMAL(5,2),
    HistoricalAtmosphere_ID VARCHAR(50),
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'atmosphericaverages');

-- Attach
ALTER TABLE AtmosphericAverages
    ATTACH PARTITION AtmosphericAverages_worker
    FOR VALUES IN ('USE');

-- ===========================================================================
-- Table: OceanicConditions
-- Description: Captures real-time oceanic measurements per region.
-- Fragmentation: Horizontal based on Region_ID prefix
--   - Master: Region_ID starts with 'USC'
--   - Worker: Region_ID starts with 'USE'
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE OceanicConditions (
    Condition_ID VARCHAR(50) PRIMARY KEY,
    Temperature DECIMAL(5,2) NOT NULL,
    Salinity DECIMAL(5,2) NOT NULL,
    Wave_Height DECIMAL(5,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Master Partition
CREATE TABLE OceanicConditions_master PARTITION OF OceanicConditions
FOR VALUES IN ('USC');

-- Foreign Table from WorkerDB
CREATE FOREIGN TABLE OceanicConditions_worker (
    Condition_ID VARCHAR(50),
    Temperature DECIMAL(5,2),
    Salinity DECIMAL(5,2),
    Wave_Height DECIMAL(5,2),
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'oceanicconditions');

-- Attach Worker Partition
ALTER TABLE OceanicConditions
ATTACH PARTITION OceanicConditions_worker FOR VALUES IN ('USE');


-- ===========================================================================
-- Table: OceanAverages
-- Description: Stores average values computed from historical data.
-- Fragmentation: Horizontal based on Region_ID prefix
-- ===========================================================================

-- Parent Table
CREATE TABLE OceanAverages (
    Average_ID VARCHAR(50) PRIMARY KEY,
    HistoricalOcean_ID VARCHAR(50),
    Avg_Temperature DECIMAL(10,2) NOT NULL,
    Avg_Salinity DECIMAL(10,2) NOT NULL,
    Avg_Wave_Height DECIMAL(10,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

-- Master Partition
CREATE TABLE OceanAverages_master PARTITION OF OceanAverages
FOR VALUES IN ('USC');

-- Foreign Table from WorkerDB
CREATE FOREIGN TABLE OceanAverages_worker (
    Average_ID VARCHAR(50),
    HistoricalOcean_ID VARCHAR(50),
    Avg_Temperature DECIMAL(10,2),
    Avg_Salinity DECIMAL(10,2),
    Avg_Wave_Height DECIMAL(10,2),
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'oceanaverages');

-- Attach Worker Partition
ALTER TABLE OceanAverages
ATTACH PARTITION OceanAverages_worker FOR VALUES IN ('USE');


-- ===========================================================================
-- Table: HistoricalOceanicData
-- Description: Tracks historical ocean data by time periods.
-- Fragmentation: Time-based (RANGE on Time_Period_Start)
-- ===========================================================================

-- Parent Table (Partitioned by Time Range)
CREATE TABLE HistoricalOceanicData (
    HistoricalOcean_ID VARCHAR(50) PRIMARY KEY,
    Time_Period_Start TIMESTAMP NOT NULL,
    Time_Period_End TIMESTAMP NOT NULL,
    Region_ID VARCHAR(10),
    CHECK (Time_Period_Start < Time_Period_End)
) PARTITION BY RANGE (Time_Period_Start);

-- Master Partition: Before 2023
CREATE TABLE HistoricalOceanicData_master PARTITION OF HistoricalOceanicData
FOR VALUES FROM ('2000-01-01') TO ('2023-01-01');

-- Foreign Table from WorkerDB
CREATE FOREIGN TABLE HistoricalOceanicData_worker (
    HistoricalOcean_ID VARCHAR(50),
    Time_Period_Start TIMESTAMP,
    Time_Period_End TIMESTAMP,
    Region_ID VARCHAR(10)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'historicaloceanicdata');

-- Attach Worker Partition: 2023 and after
ALTER TABLE HistoricalOceanicData
ATTACH PARTITION HistoricalOceanicData_worker
FOR VALUES FROM ('2023-01-01') TO ('2100-01-01');

-- ===========================================================================
-- Table: OceanCurrents (Horizontally Fragmented by Speed)
-- Description: Records ocean current data. Fragmented by Speed range:
--   - Master DB: Speed < 1.5
--   - Worker DB: Speed >= 1.5
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE OceanCurrents (
    Current_ID VARCHAR(50) PRIMARY KEY,
    Speed DECIMAL(10,2) CHECK (Speed >= 0),
    Direction DECIMAL(5,2) CHECK (Direction BETWEEN 0 AND 360),
    Recorded_At TIMESTAMP NOT NULL,
    Sensor_ID VARCHAR(50)
) PARTITION BY RANGE (Speed);

-- Master Partition: Speed < 1.5
CREATE TABLE OceanCurrents_master PARTITION OF OceanCurrents
    FOR VALUES FROM (0.0) TO (1.5);

-- Foreign Table for Worker
CREATE FOREIGN TABLE OceanCurrents_worker (
    Current_ID VARCHAR(50),
    Speed DECIMAL(10,2),
    Direction DECIMAL(5,2),
    Recorded_At TIMESTAMP,
    Sensor_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'oceancurrents');

-- Attach Worker Partition: Speed >= 1.5
ALTER TABLE OceanCurrents
    ATTACH PARTITION OceanCurrents_worker
    FOR VALUES FROM (1.5) TO (100.0);


-- ===========================================================================
-- Table: HistoricalCurrentData (Time-Based Fragmentation)
-- Description: Stores historical periods for ocean current movement.
--   - Master DB: Periods before 2023
--   - Worker DB: Periods from 2023 onward
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE HistoricalCurrentData (
    HistoricalCurrent_ID VARCHAR(50) PRIMARY KEY,
    Time_Period_Start TIMESTAMP NOT NULL,
    Time_Period_End TIMESTAMP NOT NULL,
    Current_ID VARCHAR(50),
    CHECK (Time_Period_Start < Time_Period_End)
) PARTITION BY RANGE (Time_Period_Start);

-- Master Partition: Data before 2023
CREATE TABLE HistoricalCurrentData_master PARTITION OF HistoricalCurrentData
    FOR VALUES FROM ('2000-01-01') TO ('2023-01-01');

-- Foreign Table for Worker
CREATE FOREIGN TABLE HistoricalCurrentData_worker (
    HistoricalCurrent_ID VARCHAR(50),
    Time_Period_Start TIMESTAMP,
    Time_Period_End TIMESTAMP,
    Current_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'historicalcurrentdata');

-- Attach Worker Partition: Data from 2023 onward
ALTER TABLE HistoricalCurrentData
    ATTACH PARTITION HistoricalCurrentData_worker
    FOR VALUES FROM ('2023-01-01') TO ('2035-01-01');

-- ===========================================================================
-- Table: CurrentAverages (Horizontally Fragmented by Avg_Direction)
-- Description: Stores average ocean current direction and speed.
--   - Master DB: Avg_Direction < 180
--   - Worker DB: Avg_Direction >= 180
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE CurrentAverages (
    Avg_Current_ID VARCHAR(50) PRIMARY KEY,
    Avg_Speed DECIMAL(10,2) NOT NULL,
    Avg_Direction DECIMAL(5,2) NOT NULL CHECK (Avg_Direction BETWEEN 0 AND 360),
    HistoricalCurrent_ID VARCHAR(50)
) PARTITION BY RANGE (Avg_Direction);

-- Master Partition: Direction < 180
CREATE TABLE CurrentAverages_master PARTITION OF CurrentAverages
    FOR VALUES FROM (0.0) TO (180.0);

-- Foreign Table: Worker Partition for direction ≥ 180
CREATE FOREIGN TABLE CurrentAverages_worker (
    Avg_Current_ID VARCHAR(50),
    Avg_Speed DECIMAL(10,2),
    Avg_Direction DECIMAL(5,2),
    HistoricalCurrent_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'currentaverages');

-- Attach Worker Partition
ALTER TABLE CurrentAverages
    ATTACH PARTITION CurrentAverages_worker
    FOR VALUES FROM (180.0) TO (360.1);  -- Slightly above 360 not required but keeps range safe

-- ===========================================================================
-- Table: CarbonDioxideLevels (Fragmented by CO2_Concentration)
-- ===========================================================================

-- Master DB: CO2_Concentration >= 400
CREATE TABLE CarbonDioxideLevels (
    Record_ID VARCHAR(50) PRIMARY KEY,
    Sensor_ID VARCHAR(50) NOT NULL,
    CO2_Concentration DECIMAL(10,2) NOT NULL CHECK (CO2_Concentration >= 0),
    Ocean_pH DECIMAL(5,2) CHECK (Ocean_pH BETWEEN 0 AND 14),
    Recorded_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
) PARTITION BY RANGE (CO2_Concentration);

CREATE TABLE CarbonDioxideLevels_master PARTITION OF CarbonDioxideLevels
    FOR VALUES FROM (400.00) TO (10000.00);

-- Foreign table for CO2_Concentration < 400
CREATE FOREIGN TABLE CarbonDioxideLevels_worker (
    Record_ID VARCHAR(50),
    Sensor_ID VARCHAR(50),
    CO2_Concentration DECIMAL(10,2),
    Ocean_pH DECIMAL(5,2),
    Recorded_At TIMESTAMP,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'carbondioxidelevels');

ALTER TABLE CarbonDioxideLevels
    ATTACH PARTITION CarbonDioxideLevels_worker FOR VALUES FROM (0.00) TO (400.00);


-- ===========================================================================
-- Table: StormEvents (Fragmented by Max_Wind_Speed)
-- ===========================================================================

-- Master DB: Max_Wind_Speed >= 150
CREATE TABLE StormEvents (
    Event_ID VARCHAR(50) PRIMARY KEY,
    Event_Type VARCHAR(50) NOT NULL CHECK (Event_Type IN ('Cyclone', 'Tornado', 'Hurricane')),
    Severity INT CHECK (Severity BETWEEN 1 AND 5),
    Max_Wind_Speed DECIMAL(10,2),
    Occurred_On DATE NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
) PARTITION BY RANGE (Max_Wind_Speed);

CREATE TABLE StormEvents_master PARTITION OF StormEvents
    FOR VALUES FROM (150.00) TO (500.00);

CREATE FOREIGN TABLE StormEvents_worker (
    Event_ID VARCHAR(50),
    Event_Type VARCHAR(50),
    Severity INT,
    Max_Wind_Speed DECIMAL(10,2),
    Occurred_On DATE,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'stormevents');

ALTER TABLE StormEvents
    ATTACH PARTITION StormEvents_worker FOR VALUES FROM (0.00) TO (150.00);


-- ===========================================================================
-- Table: StormCategory (Fragmented by Event_Type)
-- ===========================================================================

-- Master DB: Event_Type = 'Cyclone', 'Tornado'
CREATE TABLE StormCategory (
    Category_ID SERIAL PRIMARY KEY,
    Category_Name VARCHAR(255) NOT NULL,
    Event_Type VARCHAR(50) NOT NULL CHECK (Event_Type IN ('Cyclone', 'Tornado', 'Hurricane')),
    Max_Wind_Speed DECIMAL(10,2) NOT NULL CHECK (Max_Wind_Speed >= 0)
) PARTITION BY LIST (Event_Type);

CREATE TABLE StormCategory_master PARTITION OF StormCategory
    FOR VALUES IN ('Cyclone', 'Tornado');

CREATE FOREIGN TABLE StormCategory_worker (
    Category_ID INT,
    Category_Name VARCHAR(255),
    Event_Type VARCHAR(50),
    Max_Wind_Speed DECIMAL(10,2)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'stormcategory');

ALTER TABLE StormCategory
    ATTACH PARTITION StormCategory_worker FOR VALUES IN ('Hurricane');


-- ===========================================================================
-- Table: TsunamiWarnings (Fragmented by Risk_Level)
-- ===========================================================================

-- Master DB: Risk_Level = 'Low', 'Moderate'
CREATE TABLE TsunamiWarnings (
    Tsunami_ID VARCHAR(50) PRIMARY KEY,
    Magnitude DECIMAL(10,2) NOT NULL,
    Risk_Level VARCHAR(20) NOT NULL CHECK (Risk_Level IN ('Low', 'Moderate', 'High')),
    Issued_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
) PARTITION BY LIST (Risk_Level);

CREATE TABLE TsunamiWarnings_master PARTITION OF TsunamiWarnings
    FOR VALUES IN ('Low', 'Moderate');

CREATE FOREIGN TABLE TsunamiWarnings_worker (
    Tsunami_ID VARCHAR(50),
    Magnitude DECIMAL(10,2),
    Risk_Level VARCHAR(20),
    Issued_At TIMESTAMP,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'tsunamiwarnings');

ALTER TABLE TsunamiWarnings
    ATTACH PARTITION TsunamiWarnings_worker FOR VALUES IN ('High');


-- ===========================================================================
-- Table: FloodingData (Fragmented by Water_Level)
-- ===========================================================================

-- Master DB: Water_Level < 3.0
CREATE TABLE FloodingData (
    Flood_ID VARCHAR(50) PRIMARY KEY,
    Water_Level DECIMAL(10,2) NOT NULL CHECK (Water_Level >= 0),
    Affected_Area_Km2 DECIMAL(10,2) NOT NULL,
    Reported_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
) PARTITION BY RANGE (Water_Level);

CREATE TABLE FloodingData_master PARTITION OF FloodingData
    FOR VALUES FROM (0.00) TO (3.00);

CREATE FOREIGN TABLE FloodingData_worker (
    Flood_ID VARCHAR(50),
    Water_Level DECIMAL(10,2),
    Affected_Area_Km2 DECIMAL(10,2),
    Reported_At TIMESTAMP,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'floodingdata');

ALTER TABLE FloodingData
    ATTACH PARTITION FloodingData_worker FOR VALUES FROM (3.00) TO (100.00);


-- ===========================================================================
-- Table: PrecipitationMeasurements (Split by Measurement Type)
-- ===========================================================================

-- Master DB: Rainfall
CREATE TABLE PrecipitationMeasurements (
    Measurement_ID VARCHAR(50) PRIMARY KEY,
    Rainfall_mm DECIMAL(10,2) CHECK (Rainfall_mm >= 0),
    Snowfall_mm DECIMAL(10,2) CHECK (Snowfall_mm >= 0),
    Measured_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL,
    Type VARCHAR(10) GENERATED ALWAYS AS (
        CASE
            WHEN Snowfall_mm IS NULL THEN 'Rain'
            ELSE 'Snow'
        END
    ) STORED
) PARTITION BY LIST (Type);

CREATE TABLE PrecipitationMeasurements_master PARTITION OF PrecipitationMeasurements
    FOR VALUES IN ('Rain');

CREATE FOREIGN TABLE PrecipitationMeasurements_worker (
    Measurement_ID VARCHAR(50),
    Rainfall_mm DECIMAL(10,2),
    Snowfall_mm DECIMAL(10,2),
    Measured_At TIMESTAMP,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'precipitationmeasurements');

ALTER TABLE PrecipitationMeasurements
    ATTACH PARTITION PrecipitationMeasurements_worker FOR VALUES IN ('Snow');

-- ===========================================================================
-- Table: ClimateTrends (Horizontally Fragmented on Start_Year < 2020)
-- Description: Holds regional climate trend periods
-- Fragmentation:
--   - Master DB: Trends with Start_Year < 2020
-- ===========================================================================

CREATE TABLE ClimateTrends (
    Trend_ID VARCHAR(50) PRIMARY KEY,
    Region_ID VARCHAR(50),
    Start_Year INT NOT NULL,
    End_Year INT NOT NULL
) PARTITION BY RANGE (Start_Year);

-- Partition in Master DB for trends before 2020
CREATE TABLE ClimateTrends_master PARTITION OF ClimateTrends
    FOR VALUES FROM (2000) TO (2020);

-- Foreign table to access worker trends (2020+)
CREATE FOREIGN TABLE ClimateTrends_worker (
    Trend_ID VARCHAR(50),
    Region_ID VARCHAR(50),
    Start_Year INT,
    End_Year INT,
    Avg_Temperature_Change DECIMAL(5,2),
    Avg_Humidity_Change DECIMAL(5,2)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'climatetrends');

-- Attach foreign partition
ALTER TABLE ClimateTrends
    ATTACH PARTITION ClimateTrends_worker
    FOR VALUES FROM (2020) TO (2030);

-- ===========================================================================
-- Table: ClimateStatistics (Horizontally Fragmented via linked Trend_ID)
-- Description: Historical averages linked to trend IDs
-- Fragmentation:
--   - Master DB: Trend_IDs from trends starting before 2020
-- ===========================================================================

CREATE TABLE ClimateStatistics (
    ClimateStat_ID VARCHAR(50) PRIMARY KEY,
    Historical_Avg DECIMAL(10,2) NOT NULL,
    Trend_ID VARCHAR(50) NOT NULL
);

-- ===========================================================================
-- Table: DisasterAgency (Master DB)
-- Fragmentation: Disaster_Type IN ('Flood', 'Storm')
-- ===========================================================================

CREATE TABLE DisasterAgency (
    Agency_ID SERIAL PRIMARY KEY,
    Agency_Name VARCHAR(255) NOT NULL UNIQUE,
    Disaster_Type VARCHAR(20) NOT NULL CHECK (Disaster_Type IN ('Flood', 'Storm'))
);

-- ===========================================================================
-- Table: DisasterResponse (Horizontally Fragmented by Disaster_Type)
-- ===========================================================================

CREATE TABLE DisasterResponse (
    Response_ID VARCHAR(50) PRIMARY KEY,
    Disaster_Type VARCHAR(20) NOT NULL CHECK (Disaster_Type IN ('Flood', 'Storm', 'Tsunami')),
    Response_Time INT NOT NULL CHECK (Response_Time >= 0)
) PARTITION BY LIST (Disaster_Type);

CREATE TABLE DisasterResponse_master PARTITION OF DisasterResponse
    FOR VALUES IN ('Flood', 'Storm');

-- Worker Foreign Table
CREATE FOREIGN TABLE DisasterResponse_worker (
    Response_ID VARCHAR(50),
    Disaster_Type VARCHAR(20),
    Response_Time INT
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'disasterresponse');

ALTER TABLE DisasterResponse
    ATTACH PARTITION DisasterResponse_worker FOR VALUES IN ('Tsunami');

-- ===========================================================================
-- Table: MarineLifeCensus (Master DB - only USC region)
-- ===========================================================================

CREATE TABLE MarineLifeCensus (
    Census_ID SERIAL PRIMARY KEY,
    Species_Count INT NOT NULL CHECK (Species_Count >= 0),
    Diversity_Index DECIMAL(5,2) CHECK (Diversity_Index BETWEEN 0 AND 10),
    Recorded_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50),
    Study_ID INT,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

CREATE TABLE MarineLifeCensus_master PARTITION OF MarineLifeCensus
    FOR VALUES IN ('USC');

-- Worker Foreign Table
CREATE FOREIGN TABLE MarineLifeCensus_worker (
    Census_ID INT,
    Species_Count INT,
    Diversity_Index DECIMAL(5,2),
    Recorded_At TIMESTAMP,
    Region_ID VARCHAR(50),
    Study_ID INT
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'marinelifecensus');

ALTER TABLE MarineLifeCensus
    ATTACH PARTITION MarineLifeCensus_worker FOR VALUES IN ('USE');

-- ===========================================================================
-- Table: ResearchExpedition
-- Description: Stores metadata of expeditions. Fragmented by Region_ID prefix
-- Fragmentation:
--   - Master DB: Region_ID starts with 'USC'
-- ===========================================================================
CREATE TABLE ResearchExpedition (
    Expedition_ID SERIAL PRIMARY KEY,
    Purpose TEXT NOT NULL,
    Start_Date DATE NOT NULL,
    End_Date DATE NOT NULL,
    Region_ID VARCHAR(50) NOT NULL,
    Region_Prefix VARCHAR(3) GENERATED ALWAYS AS (SUBSTRING(Region_ID FROM 1 FOR 3)) STORED
) PARTITION BY LIST (Region_Prefix);

CREATE TABLE ResearchExpedition_master PARTITION OF ResearchExpedition
    FOR VALUES IN ('USC');

-- Foreign partition from WorkerDB
CREATE FOREIGN TABLE ResearchExpedition_worker (
    Expedition_ID INT,
    Purpose TEXT,
    Start_Date DATE,
    End_Date DATE,
    Region_ID VARCHAR(50)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'researchexpedition');

ALTER TABLE ResearchExpedition
    ATTACH PARTITION ResearchExpedition_worker
    FOR VALUES IN ('USE');

-- ===========================================================================
-- Table: ExpeditionStudy
-- Description: Links expeditions to environmental conditions
-- Fragmentation:
--   - Master DB: Condition_Type = 'Ocean', 'Atmospheric'
--   - Worker DB: Condition_Type = 'Marine Life'
-- ===========================================================================
CREATE TABLE ExpeditionStudy (
    Study_ID VARCHAR(50) PRIMARY KEY,
    Expedition_ID VARCHAR(50),
    Condition_Type VARCHAR(30) NOT NULL CHECK (Condition_Type IN ('Ocean', 'Atmospheric', 'Marine Life'))
) PARTITION BY LIST (Condition_Type);

CREATE TABLE ExpeditionStudy_master PARTITION OF ExpeditionStudy
    FOR VALUES IN ('Ocean', 'Atmospheric');

-- Foreign table from worker
CREATE FOREIGN TABLE ExpeditionStudy_worker (
    Study_ID VARCHAR(50),
    Expedition_ID VARCHAR(50),
    Condition_Type VARCHAR(30)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'expeditionstudy');

ALTER TABLE ExpeditionStudy
    ATTACH PARTITION ExpeditionStudy_worker
    FOR VALUES IN ('Marine Life');

-- ===========================================================================
-- Table: RegionalInfrastructure
-- Description: Tracks infrastructure like dams, bridges
-- Fragmentation:
--   - Master DB: Capacity >= 2000
--   - Worker DB: Capacity < 2000
-- ===========================================================================
CREATE TABLE RegionalInfrastructure (
    Infrastructure_ID SERIAL PRIMARY KEY,
    Type VARCHAR(255) NOT NULL,
    Capacity INT CHECK (Capacity >= 0),
    Maintenance_Status VARCHAR(30) NOT NULL CHECK (Maintenance_Status IN ('Active', 'Inactive', 'Under Maintenance')),
    Installed_At TIMESTAMP NOT NULL,
    Last_Maintenance_At TIMESTAMP,
    Flood_ID INT,
    Capacity_Group INT GENERATED ALWAYS AS (
        CASE WHEN Capacity >= 2000 THEN 1 ELSE 0 END
    ) STORED
) PARTITION BY LIST (Capacity_Group);

CREATE TABLE RegionalInfrastructure_master PARTITION OF RegionalInfrastructure
    FOR VALUES IN (1);

-- Foreign table from worker
CREATE FOREIGN TABLE RegionalInfrastructure_worker (
    Infrastructure_ID INT,
    Type VARCHAR(255),
    Capacity INT,
    Maintenance_Status VARCHAR(30),
    Installed_At TIMESTAMP,
    Last_Maintenance_At TIMESTAMP,
    Flood_ID INT
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'regionalinfrastructure');

ALTER TABLE RegionalInfrastructure
    ATTACH PARTITION RegionalInfrastructure_worker
    FOR VALUES IN (0);

-- ===========================================================================
-- Table: Epicenter (Horizontally Fragmented by Latitude)
-- Description: Stores epicenter coordinates of seismic activity.
--   - Master DB: Epicenter_Latitude < 0
--   - Worker DB: Epicenter_Latitude ≥ 0
-- ===========================================================================

-- Parent Partitioned Table
CREATE TABLE Epicenter (
    Epicenter_ID SERIAL PRIMARY KEY,
    Epicenter_Latitude DECIMAL(10,6) NOT NULL,
    Epicenter_Longitude DECIMAL(10,6) NOT NULL
) PARTITION BY RANGE (Epicenter_Latitude);

-- Master Partition: Southern Hemisphere (Latitude < 0)
CREATE TABLE Epicenter_master PARTITION OF Epicenter
    FOR VALUES FROM (-90.0) TO (0.0);

-- Foreign Table: Worker Partition (Latitude ≥ 0)
CREATE FOREIGN TABLE Epicenter_worker (
    Epicenter_ID INT,
    Epicenter_Latitude DECIMAL(10,6),
    Epicenter_Longitude DECIMAL(10,6)
)
SERVER worker_server
OPTIONS (schema_name 'public', table_name 'epicenter');

-- Attach Worker Partition
ALTER TABLE Epicenter
    ATTACH PARTITION Epicenter_worker
    FOR VALUES FROM (0.0) TO (90.0);

