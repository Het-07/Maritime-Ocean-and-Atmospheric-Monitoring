-- ==========================================================================================================
-- Table: GeographicalRegion (Replicated Table)
-- Description: Stores metadata about geographical regions such as time zone, proximity to shore, and ocean depth.
--              This table is replicated in both Master and Worker DB.
-- ==========================================================================================================
CREATE TABLE GeographicalRegion (
    Region_ID INT PRIMARY KEY,
    Region_Name VARCHAR(100) NOT NULL UNIQUE,
    Time_Zone VARCHAR(50) NOT NULL,
    Proximity_to_Shore VARCHAR(50),
    Depth DECIMAL(10,2) CHECK (Depth >= 0)
);

-- ===========================================================================
-- Table: Location (Fragmented Data Holder in Worker DB)
-- Description: Stores data for Region_IDs starting with 'USE' (Eastern regions)
-- ===========================================================================
CREATE TABLE Location (
    Location_ID VARCHAR(50) PRIMARY KEY,
    Latitude DECIMAL(9,6) NOT NULL CHECK (Latitude BETWEEN -90 AND 90),
    Longitude DECIMAL(9,6) NOT NULL CHECK (Longitude BETWEEN -180 AND 180),
    Region_ID VARCHAR(10) NOT NULL
);

-- ===================================================
-- Table: Sensor (holds sensors installed after 2023)
-- Used as a partition on coordinator via FDW
-- ===================================================
CREATE TABLE Sensor (
    Sensor_ID VARCHAR(50) PRIMARY KEY,
    Sensor_Type VARCHAR(30) NOT NULL,
    Status VARCHAR(20),
    Installed_At TIMESTAMP NOT NULL,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10),
    Location_ID VARCHAR(50)
);

-- ============================================================================
-- Worker DB Table: SensorReadings
-- Description: Stores sensor readings recorded from 2023 onward
-- ============================================================================

CREATE TABLE SensorReadings (
    Reading_ID VARCHAR(50) PRIMARY KEY,
    Sensor_ID VARCHAR(50) NOT NULL,
    Value DECIMAL(10,2) NOT NULL,
    Recorded_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
);

-- ============================================================================
-- Table: WeatherStation (Fragmented Data Holder in Worker DB)
-- Description: Stores metadata for Region_IDs starting with 'USE' only
-- ============================================================================
CREATE TABLE WeatherStation (
    Station_ID VARCHAR(50) PRIMARY KEY,
    Location VARCHAR(100) NOT NULL,
    Installed_At TIMESTAMP NOT NULL,
    Last_Active_At TIMESTAMP,
    Region_ID VARCHAR(10) NOT NULL
);

-- ============================================================================
-- Worker DB Table: AtmosphericConditions
-- ============================================================================
CREATE TABLE AtmosphericConditions (
    Condition_ID VARCHAR(50) PRIMARY KEY,
    Temperature DECIMAL(5,2) NOT NULL,
    Humidity DECIMAL(5,2) NOT NULL,
    Pressure DECIMAL(7,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL
);

-- ============================================================================
-- Worker DB Table: HistoricalAtmosphericData
-- ============================================================================
CREATE TABLE HistoricalAtmosphericData (
    Historical_ID VARCHAR(50) PRIMARY KEY,
    Time_Period_Start TIMESTAMP NOT NULL,
    Time_Period_End TIMESTAMP NOT NULL,
    Condition_ID VARCHAR(50)
);

-- ============================================================================
-- Worker DB Table: AtmosphericAverages
-- ============================================================================
CREATE TABLE AtmosphericAverages (
    Avg_ID VARCHAR(50) PRIMARY KEY,
    Avg_Wind_Speed DECIMAL(10,2) NOT NULL,
    Avg_Temperature DECIMAL(10,2) NOT NULL,
    Avg_Humidity DECIMAL(5,2) NOT NULL,
    HistoricalAtmosphere_ID VARCHAR(50),
    Region_ID VARCHAR(10) NOT NULL
);

-- ===========================================================================
-- Table: OceanicConditions (Worker DB)
-- Description: Captures real-time oceanic measurements for eastern regions.
-- ===========================================================================
CREATE TABLE OceanicConditions (
    Condition_ID VARCHAR(50) PRIMARY KEY,
    Temperature DECIMAL(5,2) NOT NULL,
    Salinity DECIMAL(5,2) NOT NULL,
    Wave_Height DECIMAL(5,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL
);


-- ===========================================================================
-- Table: OceanAverages (Worker DB)
-- Description: Stores average values computed from oceanic history.
-- ===========================================================================
CREATE TABLE OceanAverages (
    Average_ID VARCHAR(50) PRIMARY KEY,
    HistoricalOcean_ID VARCHAR(50),
    Avg_Temperature DECIMAL(10,2) NOT NULL,
    Avg_Salinity DECIMAL(10,2) NOT NULL,
    Avg_Wave_Height DECIMAL(10,2) NOT NULL,
    Region_ID VARCHAR(10) NOT NULL
);


-- ===========================================================================
-- Table: HistoricalOceanicData (Worker DB)
-- Description: Tracks ocean data from 2023 onwards.
-- ===========================================================================
CREATE TABLE HistoricalOceanicData (
    HistoricalOcean_ID VARCHAR(50) PRIMARY KEY,
    Time_Period_Start TIMESTAMP NOT NULL,
    Time_Period_End TIMESTAMP NOT NULL,
    Region_ID VARCHAR(10),
    CHECK (Time_Period_Start < Time_Period_End)
);

-- ===========================================================================
-- Table: OceanCurrents (Worker DB)
-- Description: Stores ocean current records where Speed >= 1.5
-- Fragmentation: Speed-based horizontal fragmentation
-- ===========================================================================
CREATE TABLE OceanCurrents (
    Current_ID VARCHAR(50) PRIMARY KEY,                     
    Speed DECIMAL(10,2) CHECK (Speed >= 0),                 
    Direction DECIMAL(5,2) CHECK (Direction BETWEEN 0 AND 360), 
    Recorded_At TIMESTAMP NOT NULL,                        
    Sensor_ID VARCHAR(50)                                   
);


-- ===========================================================================
-- Table: HistoricalCurrentData (Worker DB)
-- Description: Historical movement data for ocean currents
-- Fragmentation: Time-based horizontal fragmentation
--              - This table stores data from 2023 onwards
-- ===========================================================================
CREATE TABLE HistoricalCurrentData (
    HistoricalCurrent_ID VARCHAR(50) PRIMARY KEY,           
    Time_Period_Start TIMESTAMP NOT NULL,                   
    Time_Period_End TIMESTAMP NOT NULL,                     
    Current_ID VARCHAR(50),                                 
    CHECK (Time_Period_Start < Time_Period_End)             
);

-- ===========================================================================
-- Table: CurrentAverages (Worker DB)
-- Description: Fragmented table storing average current direction ≥ 180 degrees.
-- ===========================================================================
CREATE TABLE CurrentAverages (
    Avg_Current_ID VARCHAR(50) PRIMARY KEY,
    Avg_Speed DECIMAL(10,2) NOT NULL,
    Avg_Direction DECIMAL(5,2) NOT NULL CHECK (Avg_Direction BETWEEN 0 AND 360),
    HistoricalCurrent_ID VARCHAR(50)
);


-- ===========================================================================
-- Table: CarbonDioxideLevels
-- Fragmentation Condition: CO2_Concentration < 420 (Worker)
-- ===========================================================================
CREATE TABLE CarbonDioxideLevels (
    Record_ID VARCHAR(50) PRIMARY KEY,
    Sensor_ID VARCHAR(50),
    CO2_Concentration DECIMAL(10,2),
    Ocean_pH DECIMAL(5,2),
    Measured_At TIMESTAMP,
    Region_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: StormEvents
-- Fragmentation Condition: Max_Wind_Speed < 120 (Worker)
-- ===========================================================================
CREATE TABLE StormEvents (
    Event_ID VARCHAR(50) PRIMARY KEY,
    Event_Type VARCHAR(50),
    Max_Wind_Speed DECIMAL(10,2),
    Severity INT,
    Occurred_On DATE,
    Region_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: StormCategory
-- Fragmentation Condition: Event_Type = 'Moderate' or 'Low'
-- ===========================================================================
CREATE TABLE StormCategory (
    Category_ID SERIAL PRIMARY KEY,
    Category_Name VARCHAR(255),
    Max_Wind_Speed DECIMAL(10,2),
    Event_Type VARCHAR(20)
);

-- ===========================================================================
-- Table: TsunamiWarnings
-- Fragmentation Condition: Risk_Level IN ('Low', 'Moderate')
-- ===========================================================================
CREATE TABLE TsunamiWarnings (
    Warning_ID VARCHAR(50) PRIMARY KEY,
    Wave_Height DECIMAL(10,2),
    Risk_Level VARCHAR(20),
    Issued_At TIMESTAMP,
    Region_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: FloodingData
-- Fragmentation Condition: Water_Level < 3.0
-- ===========================================================================
CREATE TABLE FloodingData (
    Flood_ID VARCHAR(50) PRIMARY KEY,
    Water_Level DECIMAL(10,2),
    Affected_Area_Km2 DECIMAL(10,2),
    Reported_At TIMESTAMP,
    Region_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: PrecipitationMeasurements
-- Fragmentation Condition: Snowfall_mm IS NOT NULL (Worker handles snowfall data)
-- ===========================================================================
CREATE TABLE PrecipitationMeasurements (
    Measurement_ID VARCHAR(50) PRIMARY KEY,
    Rainfall_mm DECIMAL(10,2),
    Snowfall_mm DECIMAL(10,2),
    Measured_At TIMESTAMP,
    Region_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: ClimateTrends (Worker DB)
-- Description: Holds climate trends starting from 2020 onward
-- ===========================================================================
CREATE TABLE ClimateTrends (
    Trend_ID VARCHAR(50) PRIMARY KEY,
    Region_ID VARCHAR(50),
    Start_Year INT NOT NULL CHECK (Start_Year >= 2020),
    End_Year INT NOT NULL,
    Avg_Temperature_Change DECIMAL(5,2),
    Avg_Humidity_Change DECIMAL(5,2)
);

-- ===========================================================================
-- Table: ClimateStatistics (Worker DB)
-- Description: Historical averages tied to worker-side trends
-- ===========================================================================
CREATE TABLE ClimateStatistics (
    ClimateStat_ID VARCHAR(50) PRIMARY KEY,
    Historical_Avg DECIMAL(10,2) NOT NULL,
    Trend_ID VARCHAR(50)
);

-- ===========================================================================
-- Table: DisasterAgency (Worker DB)
-- Disaster_Type: Only 'Tsunami'
-- ===========================================================================
CREATE TABLE DisasterAgency (
    Agency_ID SERIAL PRIMARY KEY,
    Agency_Name VARCHAR(255) NOT NULL UNIQUE,
    Disaster_Type VARCHAR(20) NOT NULL CHECK (Disaster_Type = 'Tsunami')
);

-- ===========================================================================
-- Table: DisasterResponse (Worker Partition Only)
-- ===========================================================================
CREATE TABLE DisasterResponse (
    Response_ID VARCHAR(50) PRIMARY KEY,
    Disaster_Type VARCHAR(20) NOT NULL CHECK (Disaster_Type = 'Tsunami'),
    Response_Time INT NOT NULL CHECK (Response_Time >= 0)
);

-- ===========================================================================
-- Table: MarineLifeCensus (Worker DB - for USE region only)
-- ===========================================================================
CREATE TABLE MarineLifeCensus (
    Census_ID SERIAL PRIMARY KEY,
    Species_Count INT NOT NULL CHECK (Species_Count >= 0),
    Diversity_Index DECIMAL(5,2) CHECK (Diversity_Index BETWEEN 0 AND 10),
    Recorded_At TIMESTAMP NOT NULL,
    Region_ID VARCHAR(50),
    Study_ID INT
);

-- ===========================================================================
-- Table: ResearchExpedition
-- Description: Stores information about scientific expeditions, including 
--              purpose and the time period during which they were conducted.
--              This is maintained in both master and worker for horizontal 
--              fragmentation based on Region_ID prefix (USC/USE).
-- ===========================================================================
CREATE TABLE ResearchExpedition (
    Expedition_ID SERIAL PRIMARY KEY,
    Purpose TEXT NOT NULL,
    Start_Date DATE NOT NULL,
    End_Date DATE NOT NULL,
    Region_ID VARCHAR(50) NOT NULL
);


-- ===========================================================================
-- Table: ExpeditionStudy
-- Description: Represents studies conducted during expeditions. 
--              This holds references to condition types (Ocean, Atmospheric, etc.)
--              and is fragmented based on the Expedition_ID prefix (EXPU/EXPE).
-- ===========================================================================
CREATE TABLE ExpeditionStudy (
    Study_ID VARCHAR(50) PRIMARY KEY,
    Expedition_ID VARCHAR(50),
    Condition_Type VARCHAR(30) NOT NULL CHECK (Condition_Type IN ('Ocean', 'Atmospheric', 'Marine Life'))
);


-- ===========================================================================
-- Table: RegionalInfrastructure
-- Description: Tracks infrastructure elements installed in a region, their type, 
--              capacity, and maintenance status. Fragmentation is based on 
--              Installed_At timestamp:
--              - MasterDB handles installations before 2023
--              - WorkerDB handles installations from 2023 onwards
-- ===========================================================================
CREATE TABLE RegionalInfrastructure (
    Infrastructure_ID SERIAL PRIMARY KEY,
    Type VARCHAR(255) NOT NULL,
    Capacity INT CHECK (Capacity >= 0),
    Maintenance_Status VARCHAR(30) NOT NULL CHECK (Maintenance_Status IN ('Active', 'Inactive', 'Under Maintenance')),
    Installed_At TIMESTAMP NOT NULL,
    Last_Maintenance_At TIMESTAMP,
    Flood_ID INT
);

-- ===========================================================================
-- Table: Epicenter (Worker DB)
-- Description: Stores epicenter coordinates where Latitude ≥ 0 (Northern Hemisphere)
-- ===========================================================================
CREATE TABLE Epicenter (
    Epicenter_ID SERIAL PRIMARY KEY,
    Epicenter_Latitude DECIMAL(10,6) NOT NULL,
    Epicenter_Longitude DECIMAL(10,6) NOT NULL
);







