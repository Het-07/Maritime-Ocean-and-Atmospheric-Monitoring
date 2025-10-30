-- Worker DB: Dummy Data for Testing

-- GeographicalRegion (replicated, already added in master, replicate here as well)
INSERT INTO GeographicalRegion VALUES 
('Region_A', 'Atlantic Zone', 'UTC-3', 'Near Shore', 320.45),
('Region_B', 'Pacific Belt', 'UTC+9', 'Far Shore', 400.80);


-- Worker-only Tables
INSERT INTO HistoricalOceanicData VALUES
('HO_001', '2010-01-01', '2015-01-01', 'Region_B'),
('HO_002', '2016-01-01', '2020-12-31', 'Region_B');

INSERT INTO OceanAverages VALUES
('OA_001', 'HO_001', 18.25, 35.6, 2.3),
('OA_002', 'HO_002', 20.11, 34.8, 1.9);

INSERT INTO OceanCurrents VALUES
('OC_001', 1.5, 180.00, '2023-01-01 10:00:00', 'SEN_002'),
('OC_002', 0.9, 90.00, '2023-01-02 12:30:00', 'SEN_003');

INSERT INTO HistoricalCurrentData VALUES
('HC_001', '2022-01-01', '2022-12-31', 'OC_001'),
('HC_002', '2023-01-01', '2023-12-31', 'OC_002');

INSERT INTO CurrentAverages VALUES
('CA_001', 1.2, 185.5, 'HC_001'),
('CA_002', 1.0, 87.3, 'HC_002');

INSERT INTO Epicenter VALUES
(DEFAULT, 37.7749, -122.4194),
(DEFAULT, 35.6895, 139.6917);

INSERT INTO MarineLifeCensus VALUES
(DEFAULT, 240, 6.5, '2023-02-15 11:00:00', 'Region_B', 101),
(DEFAULT, 180, 7.2, '2023-02-20 14:00:00', 'Region_B', 102);


-- Horizontal Fragmented Worker Tables
INSERT INTO Location_worker VALUES
('LOC_003', 12.9716, 77.5946, 'Region_B'),
('LOC_004', -33.8688, 151.2093, 'Region_B');

INSERT INTO AtmosphericConditions_worker VALUES
('AC_003', 25.5, 80.2, 1005.5, 'Region_B'),
('AC_004', 27.2, 78.1, 1008.3, 'Region_B');

INSERT INTO OceanicConditions_worker VALUES
('OCOND_003', 21.0, 35.2, 1.8, 'Region_B'),
('OCOND_004', 22.5, 34.7, 2.0, 'Region_B');

INSERT INTO SensorReadings_worker VALUES
('READ_003', 'SEN_002', 22.4, '2023-03-01 10:00:00', 'Region_B'),
('READ_004', 'SEN_003', 18.9, '2023-03-01 12:00:00', 'Region_B');

INSERT INTO CarbonDioxideLevels_worker VALUES
('CDL_003', 'SEN_002', 405.5, '2023-03-01 09:00:00', 'Region_B'),
('CDL_004', 'SEN_003', 390.2, '2023-03-01 11:00:00', 'Region_B');

INSERT INTO StormEvents_worker VALUES
('ST_003', 'Hurricane', 4, '2023-03-01', 'Region_B'),
('ST_004', 'Cyclone', 3, '2023-03-02', 'Region_B');

INSERT INTO TsunamiWarnings_worker VALUES
('TW_003', 3.5, 'Moderate', '2023-03-01 08:00:00', 'Region_B'),
('TW_004', 4.1, 'High', '2023-03-01 09:30:00', 'Region_B');

INSERT INTO FloodingData_worker VALUES
('FL_003', 1.5, 12.0, '2023-03-01 07:00:00', 'Region_B'),
('FL_004', 1.2, 8.4, '2023-03-01 08:00:00', 'Region_B');

INSERT INTO PrecipitationMeasurements_worker VALUES
('PR_003', 45.5, 2.0, '2023-03-01 06:00:00', 'Region_B'),
('PR_004', 38.9, 0.0, '2023-03-01 07:00:00', 'Region_B');


-- Vertical Fragmented Worker Tables
INSERT INTO Sensor_worker VALUES
('SEN_002', 'Online', '2023-01-01 00:00:00', '2023-03-01 10:00:00', 'Region_B', 'LOC_003'),
('SEN_003', 'Offline', '2022-12-01 00:00:00', '2023-03-01 12:00:00', 'Region_B', 'LOC_004');

INSERT INTO HistoricalAtmosphericData_worker VALUES
('HATM_001', 'AC_003'),
('HATM_002', 'AC_004');

INSERT INTO ExpeditionStudy_worker VALUES
('EST_001', 'AC_003', 'OCOND_003'),
('EST_002', 'AC_004', 'OCOND_004');

INSERT INTO DisasterResponse_worker VALUES
('RESP_001', 'FL_003', 'ST_003', 'TW_003', 1),
('RESP_002', 'FL_004', 'ST_004', 'TW_004', 1);

INSERT INTO ClimateTrends_worker VALUES
('CT_001', 1.2, 5.6),
('CT_002', 0.8, 4.1);
