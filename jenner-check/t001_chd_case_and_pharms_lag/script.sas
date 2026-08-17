/**********************************************************************************************************************/

/* Purpose		Create a base dataset to extract any indication of CHD */
/* Author		Thoa Hoang */
/* Date			April 2020 */
/* Jenner bundle	Adapted from "1_Create_CHD_base_v1 23_1.sas" -- the external UOWData
			libname (restricted IDI-style health microdata on a researcher's E:\ drive)
			is replaced with a small synthetic mock table of the same shape, built inline
			via DATALINES. The PROC SQL case-definition logic and the %chd_pha macro
			(pharmaceutical dispensing lag/gap analysis) run unmodified. */

/**********************************************************************************************************************/

/* Summary */
/* Extract all publicly funded hospitalisations with a ICD9 or ICD10 diagnosis or procedure indicating Coronary Heart
Disease (CHD). Next identify people with at least two publicly funded community dispended pharmaceuticals per year,
and death registrations also indicating CHD. */

/**********************************************************************************************************************/

/* Mock input data, standing in for UOWData.nmds_diagsnew / UOWData.pharms / UOWData.mortality */

data uowdata_nmds_diagsnew;
	length new_enc_nhi $8 clin_cd $8 diag_typ $1 CC_Sys $2;
	informat evstdate ddmmyy10.;
	format evstdate ddmmyy10.;
	input new_enc_nhi $ clin_cd $ evstdate CC_Sys $ diag_typ $;
	datalines;
P00001 I219 01/03/2010 10 A
P00002 I255 15/06/2011 10 A
P00003 4109 20/01/1999 06 A
P00004 J180 05/05/2012 10 A
P00005 3530400 12/02/2013 10 O
P00006 I209 22/11/2014 10 B
;
run;

data uowdata_pharms;
	length new_enc_nhi $8;
	informat date_dispensed ddmmyy10.;
	format date_dispensed ddmmyy10.;
	input new_enc_nhi $ chemical_id date_dispensed;
	datalines;
P00001 1577 01/08/2006
P00001 1577 01/10/2006
P00001 1577 01/12/2006
P00002 2377 15/09/2007
P00002 2377 20/11/2007
P00003 1272 01/01/2008
P00004 1949 01/07/2010
P00004 1949 01/09/2010
;
run;

data uowdata_mortality;
	length new_enc_nhi $8 icda $8;
	informat dod ddmmyy10.;
	format dod ddmmyy10.;
	input new_enc_nhi $ icda $ dod;
	datalines;
P00006 I219 05/05/2015
P00007 I251 11/11/2011
;
run;

/**********************************************************************************************************************/
/*Identification - NMDS diags and procedures */
/*Still to check whether use of event end date for stroke makes a big diff*/

proc sql;
create table chdnmdbase as
select 	new_enc_nhi as unique_id,
		clin_cd as clin_code,
		evstdate as event_date,
		case 	when diag_typ = 'A' then 'NMD1'
				when diag_typ = 'B' then 'NMD2'
				when diag_typ = 'O' then 'NMD2'
				end as source
from uowdata_nmds_diagsnew
where
evstdate between '01JAN1988'd and '31DEC2018'd
and
(/* ICD 10 diags */
	(CC_Sys in ('10','12') and diag_typ in ('A','B') and substr(clin_cd,1,3) in ('I20','I21','I22','I23','I24','I25'))
or
	(CC_Sys in ('10','12') and diag_typ in ('A','B') and substr(clin_cd,1,4) in ('Z951','Z952'))
or

/* ICD 10 ops */
	(CC_Sys in ('10','12') and diag_typ in ('O') and substr(clin_cd,1,7) in ('3530400', '3530500', '3531000', '3531001', '3531002', '3849700',
			'3849701', '3849702', '3849703', '3849704', '3849705', '3849706', '3849707', '3850000', '3850001', '3850002', '3850003',
			'3850004', '3850300', '3850301', '3850302', '3850303', '3850304', '3863700', '9020100', '9020101', '9020102', '9020103'))
or

/* ICD 9 diags */
	(CC_Sys = '06' and diag_typ in ('A','B') and substr(clin_cd,1,3) in ('410','411','412','413','414'))
or
	(CC_Sys = '06' and diag_typ in ('A','B') and substr(clin_cd,1,5) in ('V4581','V4582'))

or

/* ICD 9 ops */
	(CC_Sys = '06' and diag_typ in ('O') and substr(clin_cd,1,4) in ('3601', '3602', '3603', '3604', '3605', '3606','3607', '3610', '3611',
	'3612', '3613', '3614', '3615', '3616'))
)
order by 1,3;

quit;

/*Identification - Pharms*/
/*Notes - potentially use the form ID or concatenated version of TG and chemical ID
		   - *exclude admin records?*/
proc sql;
create table chdpharmsbase1 as
select 	new_enc_nhi as unique_id,
		put(chemical_id,6.) as clin_code, /*Thoa*//*chemical_id,4.*/
		date_dispensed as event_date,
		'PHA' as source
from uowdata_pharms
where
date_dispensed between '1JAN2005'd and '30JUN2019'd
and
chemical_id in (1577,2377,2836,1272,1949)
order by 1,3;
quit;

/*Identify dispensings within the financial year of interest and sort the result.*/

%macro chd_pha(fstart,fend,finyear);

data chdpharmsbase2;
set chdpharmsbase1;
where event_date between "01Jul&fstart"d and "30Jun&fend"d;
run;

proc sort data=chdpharmsbase2;
by unique_id event_date;
run;

/* Create a lag variable and then calculate the number of days between dispensings for each person. The lag for the
first dispensing per person is a null value. */

data chdpharmsbase3;
set chdpharmsbase2;
by unique_id;
format lag_date ddmmyy10.;
lag_date = lag(event_date);
if first.unique_id then lag_date = .;
daysbetwn = event_date-lag_date;
run;

/* Exclude the  first dispensing (null value) and records where there is more than one year (366 days) between dispensings. This
means that only people with two or more dispensings remain. It also means that the date of first incidence date within
the Pharmaceutical  Collection will be the date of second dispensing.*/

data chdpharmsbase4;
set chdpharmsbase3;
where . < daysbetwn <= 366;
run;

/*Keep the first record for each person.*/

data chdpharmsbase5&finyear;
set chdpharmsbase4;
by unique_id;
keep unique_id event_date;
if first.unique_id then output;
run;
%mend chd_pha;

%chd_pha(2006,2007,200607);

/*Identification - Mortality*/

proc sql;
create table chdmorbase as
select	new_enc_nhi as unique_id,
		icda as clin_code,
		dod as event_date,
		'CHD' as cod,
		'MOR' as source
from uowdata_mortality
where
dod between '01JAN2000'd and '31DEC2016'd
and
substr(icda,1,3) in ('I20','I21','I22','I23','I24','I25')
order by 1,3;
quit;

/*Combine records from NMDS and the Mortality Collection. Only keep the unique_id
and event_date and then sort the results.*/

data chdbase1;
set chdnmdbase chdmorbase;
keep unique_id event_date;
run;

proc sort data=chdbase1;
by unique_id event_date;
run;

/*Identify all events for each person and keep the event that happened first.*/

data chdbase2;
set chdbase1;
by unique_id;
if first.unique_id then output;
run;

/*Create an disease episode for each person. The episode starts on the first event found within the data and ends after
99 years, essentially meaning there is no end date for CHD.*/

proc sql;
create table chdbase3 as
SELECT
unique_id,
event_date as epi_sd,
INTNX('year',event_date,99,"sameday") FORMAT=ddmmyy10. as epi_ed
FROM chdbase2;
quit;

proc print data=chdbase3 noobs;
	title "CHD disease episodes (unique_id, epi_sd, epi_ed)";
run;

proc print data=chdpharmsbase5200607 noobs;
	title "CHD via >=2 pharmaceutical dispensings within FY2006-07 (chd_pha macro)";
run;

/**********************************************************************************************************************/
