/**********************************************************************************************************************/

/* Purpose		Create a base dataset to extract any indication of the breast (female) cancer */
/* Author		Thoa Hoang */
/* Date			April 2020 */
/* Jenner bundle	Adapted from "BRE_base_v3.sas" -- the external UOWData libname
			(restricted IDI-style health microdata) is replaced with a small synthetic
			mock table of the same shape, via DATALINES. The macro-parameterized PROC SQL
			case-definition logic (%let DISEASE / ICD10 / CAN_END / MOR_END) runs unmodified. */

/**********************************************************************************************************************/

/* Summary */
/* This code is written to create baseline data for the breast (female) cancer rates.
The code extracts all cancer and deaths registrations with site code or underlying cause of death indicating the disease. */

/**********************************************************************************************************************/

/* Mock input data, standing in for UOWData.cancer / UOWData.mortality */

data uowdata_cancer;
	length new_enc_nhi $8 site $8;
	informat diag_date ddmmyy10.;
	format diag_date ddmmyy10.;
	input new_enc_nhi $ site $ diag_date;
	datalines;
P00101 C500 05/03/2005
P00102 C501 12/07/2010
P00103 C349 20/01/2012
P00104 C502 01/11/2016
P00105 C61  15/06/2009
;
run;

data uowdata_mortality;
	length new_enc_nhi $8 icda $8;
	informat dod ddmmyy10.;
	format dod ddmmyy10.;
	input new_enc_nhi $ icda $ dod;
	datalines;
P00106 C500 10/10/2014
P00107 I219 01/01/2011
;
run;

/**********************************************************************************************************************/

/* UPDATE THESE MACROS */

%let DISEASE=BRE;
%let cause_of_death ='BRE';
%let ICD10 ='C50';
%let CAN_END =2018; /*The most up-to-date data available for the Cancer Registry.*/
%let MOR_END =2016; /*The most up-to-date data for the Mortality Collection.*/

/**********************************************************************************************************************/

/*Identification - Cancer Registry Events*/

proc sql;
create table &DISEASE._cancer_base1 as
SELECT 	new_enc_nhi as unique_id,
		site as clin_code,
		diag_date as event_date,
		'CAN' as source
FROM uowdata_cancer
WHERE ((substr(site,1,3) in (&ICD10)))
	and diag_date between'01JAN1991'd and "31DEC&CAN_END"d ;
quit;

/*Identification - Mortality Collection */

proc sql;
create table &DISEASE._mort_base1 as
SELECT 	new_enc_nhi as unique_id,
		icda,
		&cause_of_death as cod,
		'MOR' as source
FROM uowdata_mortality
WHERE ((substr(icda,1,3) in (&ICD10)))
	and dod between '01JAN2000'd and "31DEC&MOR_END."d ;
quit;

proc print data=&DISEASE._cancer_base1 noobs;
	title "BRE cancer registry case base";
run;

proc print data=&DISEASE._mort_base1 noobs;
	title "BRE mortality case base";
run;

/**********************************************************************************************************************/
