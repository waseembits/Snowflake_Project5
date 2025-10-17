-- Create a new database
CREATE DATABASE data_design;

-- Switch to the newly created database
USE DATABASE data_design;

-- Create a schema for staging data
CREATE SCHEMA staging;

-- Switch to the staging schema
USE SCHEMA staging;

-- 1. Create a file format for CSV
CREATE OR REPLACE FILE FORMAT csv_format
    TYPE = 'CSV'
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    NULL_IF = ('NULL', 'null');

    CREATE OR REPLACE STAGE csv_stage 
    FILE_FORMAT = csv_format;

list @csv_stage;


CREATE OR REPLACE TABLE lv_precipitation (
    date DATE,
    precipitation STRING,
    precipitation_normal STRING
);


CREATE OR REPLACE TABLE lv_temperature (
    date DATE,
    min DOUBLE,
    max DOUBLE,
    normal_min DOUBLE,
    normal_max DOUBLE
);


COPY INTO lv_precipitation
FROM @csv_stage/USW00093134-LOS_ANGELES_DOWNTOWN_USC-precipitation-inch.csv.gz
FILE_FORMAT = (FORMAT_NAME = csv_format);

-- Load temperature data
COPY INTO lv_temperature
FROM @csv_stage/USW00093134-temperature-degreeF.csv.gz
FILE_FORMAT = (FORMAT_NAME = csv_format);

select * from lv_temperature;
select * from lv_precipitation;


---------------------------------------------------------------------


CREATE DATABASE data_design_class;
use database data_design_class;

 CREATE SCHEMA staging_class;
 USE SCHEMA staging_class;

 create or replace file format jsonformat type='JSON' strip_outer_array=true;

-- Create a stage for JSON files using the defined format
create or replace stage json_stage file_format = jsonformat;
list @json_stage;

CREATE OR REPLACE STORAGE INTEGRATION S3_INTEGRATION
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::968626155769:role/snowflake-role-home'
  ENABLED = TRUE
  STORAGE_ALLOWED_LOCATIONS = ('s3://data-loading-sam');

  CREATE OR REPLACE STAGE s3_json_stage
URL = 's3://data-loading-sam/json-files-data/'
STORAGE_INTEGRATION = s3_integration
FILE_FORMAT = jsonformat;

LIST @s3_json_stage;



create or replace table yelp_academic_dataset_business(recordjson variant);
create or replace table yelp_academic_dataset_checkin(recordjson variant);
create or replace table yelp_academic_dataset_covid_features(recordjson variant);
create or replace table yelp_academic_dataset_review(recordjson variant);
create or replace table yelp_academic_dataset_tip(recordjson variant);
create or replace table yelp_academic_dataset_user(recordjson variant);

select 
     recordjson:"address" ::string as address
     from yelp_academic_dataset_business;

COPY INTO yelp_academic_dataset_business
FROM @s3_json_stage/yelp_academic_dataset_business.json
FILE_FORMAT = (FORMAT_NAME = jsonformat);


COPY INTO yelp_academic_dataset_checkin
FROM @s3_json_stage/yelp_academic_dataset_checkin.json
FILE_FORMAT = (FORMAT_NAME = jsonformat);


COPY INTO yelp_academic_dataset_covid_features
FROM @s3_json_stage/yelp_academic_dataset_covid_features.json
FILE_FORMAT = (FORMAT_NAME = jsonformat);

COPY INTO yelp_academic_dataset_tip
FROM @s3_json_stage/yelp_academic_dataset_tip.json
FILE_FORMAT = (FORMAT_NAME = jsonformat);

-- Load user data
COPY INTO yelp_academic_dataset_user
FROM @s3_json_stage/yelp_academic_dataset_user.json
FILE_FORMAT = (FORMAT_NAME = jsonformat);

COPY INTO yelp_academic_dataset_review
FROM @json_stage/yelp_academic_dataset_review.json.gz
FILE_FORMAT = (FORMAT_NAME = jsonformat);


SELECT
  recordjson:"business_id"::STRING        AS business_id,
  recordjson:"name"::STRING               AS name,
  recordjson:"address"::STRING            AS address,
  recordjson:"city"::STRING               AS city,
  recordjson:"state"::STRING              AS state,
  recordjson:"postal_code"::STRING        AS postal_code,
  recordjson:"latitude"::FLOAT            AS latitude,
  recordjson:"longitude"::FLOAT           AS longitude,
  recordjson:"stars"::FLOAT               AS stars,
  recordjson:"review_count"::INT          AS review_count,
  recordjson:"is_open"::INT               AS is_open,
  recordjson:"categories"::STRING         AS categories,
  recordjson:"attributes":"ByAppointmentOnly"::STRING AS by_appointment_only
FROM yelp_academic_dataset_business
limit 1;


-----------------------------------------------------------------------------------------

use database data_design_class;
CREATE schema ODS;
use schema ODS;


create or replace table "GEOGRAPHY"(
    "geography_id" number identity primary key,
    "address" string,
    "latitude" double,
    "longitude" double,
    "postal_code" string,
    "city" string,
    "state" string
);

insert into "GEOGRAPHY"("address", "latitude", "longitude", "postal_code", "city", "state")
select distinct
    RECORDJSON:address,
    RECORDJSON:latitude,
    RECORDJSON:longitude,
    RECORDJSON:postal_code,
    RECORDJSON:city,
    RECORDJSON:state
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_BUSINESS;

create or replace table "BUSINESS"(
    "business_id" string primary key,
    "geography_id" number references data_design.ODS."GEOGRAPHY"("geography_id"),
    "name" string,
    "is_open" string,
    "stars" double
);


insert into "BUSINESS"
select distinct
    RECORDJSON:business_id,
    g."geography_id",
    RECORDJSON:name,
    RECORDJSON:is_open,
    RECORDJSON:stars
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_BUSINESS as b
join 
    data_design_class.ODS."GEOGRAPHY" as g
on
    RECORDJSON:city = g."city" and
    RECORDJSON:address = g."address" and
    RECORDJSON:latitude = g."latitude" and
    RECORDJSON:longitude = g."longitude" and
    RECORDJSON:state = g."state";

create or replace table "CHECKIN"(
    "business_id" string primary key references data_design_class.ODS."BUSINESS"("business_id"),
    "date" string

);

insert into "CHECKIN"
select 
    RECORDJSON:business_id,
    RECORDJSON:date
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_CHECKIN;


    
    create or replace table "CUSTOMER"(
    "customer_id" string primary key,
    "average_stars" double,
    "fans" number,
    "review_count" number,
    "name" string
);


insert into "CUSTOMER"
select 
    RECORDJSON:user_id,
    RECORDJSON:average_stars,
    RECORDJSON:fans,
    RECORDJSON:review_count,
    RECORDJSON:name
from 
   data_design_class.staging_class.YELP_ACADEMIC_DATASET_USER;

create or replace table "COVID"(
  "business_id" string primary key references data_design_class.ODS."BUSINESS"("business_id"),
  "call_action" string,
  "covid_banner" string,
  "grubhub" string,
  "request_a_quote" string,
  "temporary_closed" string,
  "virtual_services" string,
  "delivery_or_takeout" string,
  "highlights" string
);


insert into "COVID"
select 
    RECORDJSON:"Call To Action enabled",
    RECORDJSON:"Covid Banner",
    RECORDJSON:"Grubhub enabled",
    RECORDJSON:"Request a Quote Enabled",
    RECORDJSON:"Temporary Closed Until",
    RECORDJSON:"Virtual Services Offered",
    RECORDJSON:business_id,
    RECORDJSON:"delivery or takeout",
    RECORDJSON:highlights
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_COVID_FEATURES;


create or replace table "REVIEW"(
    "review_id" string primary key,
    "business_id" string references data_design_class.ODS."BUSINESS"("business_id"),
    "date" date,
    "cool" number,
    "funny" number,
    "stars" double,
    "useful" double,
    "user_id" string references data_design_class.ODS."CUSTOMER"("customer_id")
);


insert into "REVIEW"
select
    RECORDJSON:review_id,
    RECORDJSON:business_id,
    RECORDJSON:date::date,
    RECORDJSON:cool,
    RECORDJSON:funny,
    RECORDJSON:stars,
    RECORDJSON:useful,
    RECORDJSON:user_id
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_REVIEW;


create or replace table "TIP"(
  "business_id" string primary key references data_design_class.ODS."BUSINESS"("business_id"),
  "compliment_count" number,
  "date" date,
  "user_id" string references data_design_class.ODS."CUSTOMER"("customer_id")
);


insert into "TIP"
select 
    RECORDJSON:business_id,
    RECORDJSON:compliment_count,
    RECORDJSON:date,
    RECORDJSON:user_id
from 
    data_design_class.staging_class.YELP_ACADEMIC_DATASET_TIP;


create or replace table "TEMPERATURE"(
    "date" date primary key,
    "min_temp" double,
    "max_temp" double,
    "normal_min" double,
    "normal_max" double
);

insert into "TEMPERATURE"(
    "date", "min_temp", "max_temp", "normal_min", "normal_max"
)
select 
    date Date,
    min double,
    max double,
    normal_min double,
    normal_max double
from 
    data_design.staging.lv_temperature;

create or replace table "PRECIPITATION"(
    "date" date primary key,
    "precipitation" string,
    "precipitation_normal" double
);


insert into "PRECIPITATION"(
    "date", "precipitation", "precipitation_normal"
)
select 
    date,
    precipitation,
    precipitation_normal
from 
    data_design.staging.lv_precipitation;

    select * from GEOGRAPHY;

------------------------------------------------------------------------------------------------------------

use database data_design_class;
use database;
create schema DWHH;
USE SCHEMA DWHH;

create or replace table "DIM_CUSTOMER"(
    "customer_id" string primary key,
    "name" string,
    "average_stars" double,
    "fans" number,
    "review_count" number
);

insert into "DIM_CUSTOMER"
select distinct
    "customer_id",
    "name",
    "average_stars",
    "fans",
    "review_count"
from data_design_class.ODS."CUSTOMER";


create or replace table "DIM_TEMPERATURE"(
    "date" DATE primary key,
    "min_temp" double,
    "max_temp" double,
    "normal_min" double,
    "normal_max" double
);

insert into "DIM_TEMPERATURE"
select distinct
    "date",
    "min_temp",
    "max_temp",
    "normal_min",
    "normal_max"
from 
    data_design_class.ODS."TEMPERATURE";



create or replace table "DIM_PRECIPITATION"(
    "date" DATE primary key,
    "precipitation" string,
    "precipitation_normal" string
);


insert into "DIM_PRECIPITATION"
select distinct
    "date",
    "precipitation",
    "precipitation_normal"
from 
    data_design_class.ODS."PRECIPITATION";

create or replace table "DIM_BUSINESS"(
    "business_id" string primary key,
    "name" string,
    "is_open" number,
    "stars" double,
    "city" string,
    "state" string,
    "postal_code" string,
    "checkin_dates" string
);


insert into "DIM_BUSINESS"(
    "business_id",
    "name",
    "is_open",
    "stars",
    "city",
    "state",
    "postal_code",
    "checkin_dates"
)
select
    b."business_id",
    b."name",
    b."is_open",
    b."stars",
    g."city",
    g."state",
    g."postal_code",
    ch."date"
from data_design_class.ODS."BUSINESS" as b 
join data_design_class.ODS."GEOGRAPHY" as g on b."geography_id" =  g."geography_id"
join data_design_class.ODS."CHECKIN" as ch on b."business_id" = ch."business_id";



create or replace table "FACT"(
    "fact_id" string primary key,
    "business_id" string references data_design_class.DWHH."DIM_BUSINESS"("business_id"),
    "customer_id" string references data_design_class.DWHH."DIM_CUSTOMER"("customer_id"),
    "date" date references data_design_class.DWHH."DIM_TEMPERATURE"("date" ),
    "stars" double
);


insert into "FACT"
select
    r."review_id",
    r."business_id",
    r."user_id",
    r."date",
    r."stars"
from
    data_design_class.ODS."REVIEW" as r;


select * from DIM_BUSINESS;

select * from FACT;

select * from DIM_CUSTOMER;


select AVG("stars") as higheststarrating, B."city", C."review_count" from FACT F where 
inner join DIM_BUSINESS B on B."business_id" = F."business_id"
inner join DIM_CUSTOMER C on C."customer_id" = F."customer_id"
order by AVG("stars");