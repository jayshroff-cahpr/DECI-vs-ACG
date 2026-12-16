libname MA 'P:\avma2\j10s\HCC\Medicare Advantage HCC calc\Results V28\Overall';
libname TM 'P:\avma2\j10s\HCC\Traditional Medicare HCC calc\Results V28';
libname proj 'P:\avma1\j10s\HCCs MA vs TM';


%macro AllYears (yr =);
*AND hkcu_hspc_stays = . HOSPICE?
*Combine MBSF 2021;
*Include only those with both Part A and B for both MA and FFS;
*Exclude Beneficiaries with ESRD;
*Exclude those not in 20% sample;

/* CHANGE 10/01/2026 (Fix 1): KEEP list
   - hkccontr01 replaced with hkccontr06: June contract is now used to assign MA/FFS and contract
   - Year removed from KEEP: it is not created until the next step (was causing a log warning)
   - HKEBI1 ... HKEBI12 shortened to HKEBI1-HKEBI12 (no change in what is kept)
   - New enrollees removed*/
data mbsf_combined (KEEP = bene_id_18900 HKEBI1 HKEBI2 HKEBI3 HKEBI4 HKEBI5 HKEBI6 HKEBI7 HKEBI8 HKEBI9 HKEBI10 HKEBI11 HKEBI12 HKESRD HKCU_HSPC_STAYS HKDUAL1-HKDUAL12 
HKHMO1-HKHMO12 hkcuren Hkdob HKCOVST hkpct5or20 Year hkccontr06 hkrtrace hksex hkstate); /*Including contract month 6 instead of 1 - 10/01/2026*/
set claims.hk100ann_bid_&yr.;
if (hkebi1 in ('C', '3') and hkebi2 in ('C', '3') and hkebi3 in ('C', '3') and hkebi4 in ('C', '3') and hkebi5 in ('C', '3') and hkebi6 in ('C', '3') and hkebi7 in ('C', '3')
and hkebi8 in ('C', '3') and hkebi9 in ('C', '3') and hkebi10 in ('C', '3') and hkebi11 in ('C', '3') and hkebi12 in ('C', '3')) 
AND hkesrd ^= "Y" and HKCU_HSPC_STAYS = . and hkpct5or20 in ('01', '04','15')
/*Removing new enrollees in 2023 - 10/01/2026*/
and Year(HKCOVST) ^= &yr. then output;
run;


/* CHANGE 10/01/2026 (Fix 1): June (month 6) rule
   June now decides MA vs FFS and the contract, for both the numerator and the denominator.
   Before: numerator used MA months from hkhmo1-12; denominator used the December contract. */

/* Employer (E) contracts in June are dropped: they count as neither MA nor FFS */

data mbsf_combined_1;
set mbsf_combined;
	Year = &yr.;

	*June (month 6) decides MA vs FFS and the contract;
	*Drop employer (E) contracts in June;
	if hkccontr06 =: 'E' then delete;

	*MA in June: HMO indicator says MA AND there is a real contract;
	*FFS in June: HMO indicator says not MA AND there is no contract;
	*Drop the rare records where the two June fields disagree;
	if hkhmo6 in ('1','2','A','B','C') and hkccontr06 not in ('N','0','') then MA = 1;
	else if hkhmo6 not in ('1','2','A','B','C') and hkccontr06 in ('N','0','') then MA = 0;
	else delete;

	length Contract_Number $5;
	if MA = 1 then Contract_Number = hkccontr06; else Contract_Number = '';

	*Monthly dual status (unchanged, minus the unused FullDualMonths counter);
	array Month(*) $25 Month1-Month12;
	array dual (*) hkdual1-hkdual12;
	do i=1 to dim(dual);
		if dual(i) in ("02","04","08") then Month(i) = "Full Dual";
		else if dual(i) in ("01", "03", "05", "06") then Month(i) = "Partial Dual";
		else Month(i) = "Non Dual";
	end;
	drop i;

	do i=1 to dim(Month);
		if Month(i) = "Non Dual" and hkcuren = "0" then Month(i) = "Non Dual Aged"; else Month(i)=Month(i);
		if Month(i) = "Non Dual" and hkcuren in ("1","3") then Month(i) = "Non Dual Disabled"; else Month(i)=Month(i);
		if Month(i) = "Partial Dual" and hkcuren = "0" then Month(i) = "Partial Dual Aged"; else Month(i)=Month(i);
		if Month(i) = "Partial Dual" and hkcuren in ("1","3") then Month(i) = "Partial Dual Disabled"; else Month(i)=Month(i);
		if Month(i) = "Full Dual" and hkcuren = "0" then Month(i) = "Full Dual Aged"; else Month(i)=Month(i);
		if Month(i) = "Full Dual" and hkcuren in ("1","3") then Month(i) = "Full Dual Disabled"; else Month(i)=Month(i);
	end;
	drop i;

	*All 12 month labels are kept, so the HCC score is averaged over the full year;
run;

*Check: how many people are MA vs FFS in June;
proc freq data=mbsf_combined_1;
tables MA;
run;



*Add in institution too;

/*data Institution (keep=bene_id_18900 hee_from hee_thru hee_type);*/
/*set rhf.v4_all_epb_2015_2022;*/
/*if hee_type =: '01' or hee_type =: '02' or hee_type =: '03' then output;*/
/*run;*/

%local src;
%if      &yr <= 2018 %then %let src = rhf.v4_all_epb_2015_2022;
%else %if &yr <= 2023 %then %let src = rhf.v4_all_epb_2018_2023;
%else                      %let src = ;   /* out of range */

%if &src = %then %do;
    %put WARNING: No dataset defined for year &yr;
    %return;
%end;

data Institution (keep=bene_id_18900 hee_from hee_thru hee_type);
set &src;
if hee_type =: '01' or hee_type =: '02' or hee_type =: '03' then output;
run;



data Institution_2; 
  set Institution; 

  /* Extract year from from_date and thru_date */
  year_from = year(hee_from);
  year_thru = year(hee_thru);

  /* Loop through the years and calculate days for each year */
  do year = year_from to year_thru;
    start_date = max(hee_from, mdy(1, 1, year));
    end_date = min(hee_thru, mdy(12, 31, year));

    /* Calculate the number of days for the current year */
    days_in_year = end_date - start_date + 1;

    /* Create a dynamic column name based on the year */
    column_name = cats('days_', year);

    /* Assign the number of days to the dynamic column */
    output;
  end;

  drop from_date thru_date year_from year_thru start_date end_date;
run;

PROC SQL;
CREATE TABLE Institution_3 as
select bene_id_18900, year, sum(days_in_year) as TotalDaysInstitution
from work.institution_2
group by bene_id_18900, year
order by bene_id_18900, year;
quit;




/*(keep=bene_id_18900 orec ltimcaid nemcaid dob sex agef score_community_na score_community_nd score_community_fba */
/*score_community_fbd score_community_pba score_community_pbd score_institutional score_new_enrollee score_snp_new_enrollee year)*/

*Use existing MA HCC scores;
**Overall MA Score;
data HCC_MA_Cohort ;
set MA.person_&yr.;
Year = &yr.;
run;



*Merge the HCC scores with the filtered;
*added ma = 1 filter;
*keeping the dual variable also only for the 6th month;
proc sql;
create table HCC_MA_Cohort_1 as
select distinct a.*, b.hkcuren, b.hkdual6, b.MA, b.Contract_Number, b.hkstate,
b.Month1,b.Month2,b.Month3,b.Month4,b.Month5,b.Month6,b.Month7,b.Month8,b.Month9,b.Month10,b.Month11,b.Month12
from HCC_MA_Cohort a inner join mbsf_combined_1 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
where b.MA = 1;
quit;



*Merging Institutional Information to the data;
proc sql;
create table HCC_MA_Cohort_3 as
select a.*, case when a.bene_id_18900=b.bene_id_18900 and a.year=b.year and b.TotalDaysInstitution>=100 then 1 else 0 end as Institution, b.TotalDaysInstitution
from HCC_MA_Cohort_1 a left join Institution_3 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
order by a.bene_id_18900, a.year;
quit;



/* CHANGE 10/01/2026 (Fix 2): scoring hierarchy
   - SCORE_NEW_ENROLLEE line removed: new enrollees are no longer in the cohort
   - "NewEnrollee = 0 and" removed from every line: the variable no longer exists
   Order is now: institutional first, then the community segment for that month */
data Merge_final_HCC_Score;
set HCC_MA_Cohort_3;
	array Month(*) Month1-Month12;
	array FinalScoreMonth (12) FinalScoreMonth1-FinalScoreMonth12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then FinalScoreMonth(i) = SCORE_INSTITUTIONAL;
		else if Institution = 0 and Month(i) = "Full Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBD;
		else if Institution = 0 and Month(i) = "Partial Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBD;
		else if Institution = 0 and Month(i) = "Non Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Compute a final average score over all 12 months;
	Avg_FinalScore = mean(of FinalScoreMonth1-FinalScoreMonth12);

	*June group: one group per person, used later for group-level DECI;
	length Group $2;
	if Institution = 1 then Group = "IN";
	else if hkdual6 in ("02","04","08") then Group = "FD";
	else if hkdual6 in ("01","03","05","06") then Group = "PD";
	else Group = "ND";

	*Get a score in each month for 4 categories, institutional, no medicaid, partial medicaid, full medicaid;
	array Institution_Score(12) Institution_Score1-Institution_Score12;
	array NoMedicareScore(12) NoMedicareScore1-NoMedicareScore12;
	array PartialMedicareScore(12) PartialMedicareScore1-PartialMedicareScore12;
	array FullMedicareScore(12) FullMedicareScore1-FullMedicareScore12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then Institution_Score(i) = SCORE_INSTITUTIONAL;
		if Institution = 0 and Month(i) = "Full Dual Aged" then FullMedicareScore(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FullMedicareScore(i) = SCORE_COMMUNITY_FBD;
		if Institution = 0 and Month(i) = "Partial Dual Aged" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBD;
		if Institution = 0 and Month(i) = "Non Dual Aged" then NoMedicareScore(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then NoMedicareScore(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Calculate averages of each category over 12 months;
	Institution_Score_Avg = mean(of Institution_Score1-Institution_Score12);
	NoMedicareScore_Avg = mean(of NoMedicareScore1-NoMedicareScore12);
	PartialMedicareScore_Avg = mean(of PartialMedicareScore1-PartialMedicareScore12);
	FullMedicareScore_Avg = mean(of FullMedicareScore1-FullMedicareScore12);
RUN;

/* CHANGE 10/01/2026 (Fix 2): NewEnrolleeScore_Avg removed from the var list;
   second proc means added to check count and average score by June group */
proc means data=Merge_final_HCC_Score;
var Avg_FinalScore Institution_Score_Avg NoMedicareScore_Avg PartialMedicareScore_Avg FullMedicareScore_Avg; 
run;

*Check: average score and count by June group;
proc means data=Merge_final_HCC_Score n mean;
class Group;
var Avg_FinalScore;
run;





******Create the same avg scores for scores without chart reviews;
libname ncr 'P:\avma2\j10s\HCC\Medicare Advantage HCC calc\Results V28\Results Without CRs';
*Use existing MA HCC scores;
**Overall MA Score;
data HCC_MA_Cohort_ncr ;
set ncr.person_withoutcr_&yr.;
Year = &yr.;
run;



*Merge the HCC scores with the filtered;
/* CHANGE 10/01/2026 (Fix 2): same edits as the main MA block above
   (MA = 1 in June only, new-enrollee scoring removed, June Group added, 12-month average) */
proc sql;
create table HCC_MA_Cohort_1_ncr as
select distinct a.*, b.hkcuren, b.hkdual6, b.MA, b.Contract_Number,
b.Month1,b.Month2,b.Month3,b.Month4,b.Month5,b.Month6,b.Month7,b.Month8,b.Month9,b.Month10,b.Month11,b.Month12
from HCC_MA_Cohort_ncr a inner join mbsf_combined_1 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
where b.MA = 1;
quit;



*Merging Institutional Information to the data;
proc sql;
create table HCC_MA_Cohort_3_ncr as
select a.*, case when a.bene_id_18900=b.bene_id_18900 and a.year=b.year and b.TotalDaysInstitution>=100 then 1 else 0 end as Institution, b.TotalDaysInstitution
from HCC_MA_Cohort_1_ncr a left join Institution_3 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
order by a.bene_id_18900, a.year;
quit;


*Hierarchy of scores based on category;
data Merge_final_HCC_Score_ncr;
set HCC_MA_Cohort_3_ncr;
	array Month(*) Month1-Month12;
	array FinalScoreMonth (12) FinalScoreMonth1-FinalScoreMonth12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then FinalScoreMonth(i) = SCORE_INSTITUTIONAL;
		else if Institution = 0 and Month(i) = "Full Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBD;
		else if Institution = 0 and Month(i) = "Partial Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBD;
		else if Institution = 0 and Month(i) = "Non Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Compute a final average score over all 12 months;
	Avg_FinalScore = mean(of FinalScoreMonth1-FinalScoreMonth12);

	*June group: one group per person, used later for group-level DECI;
	length Group $2;
	if Institution = 1 then Group = "IN";
	else if hkdual6 in ("02","04","08") then Group = "FD";
	else if hkdual6 in ("01","03","05","06") then Group = "PD";
	else Group = "ND";

	*Get a score in each month for 4 categories, institutional, no medicaid, partial medicaid, full medicaid;
	array Institution_Score(12) Institution_Score1-Institution_Score12;
	array NoMedicareScore(12) NoMedicareScore1-NoMedicareScore12;
	array PartialMedicareScore(12) PartialMedicareScore1-PartialMedicareScore12;
	array FullMedicareScore(12) FullMedicareScore1-FullMedicareScore12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then Institution_Score(i) = SCORE_INSTITUTIONAL;
		if Institution = 0 and Month(i) = "Full Dual Aged" then FullMedicareScore(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FullMedicareScore(i) = SCORE_COMMUNITY_FBD;
		if Institution = 0 and Month(i) = "Partial Dual Aged" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBD;
		if Institution = 0 and Month(i) = "Non Dual Aged" then NoMedicareScore(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then NoMedicareScore(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Calculate averages of each category over 12 months;
	Institution_Score_Avg = mean(of Institution_Score1-Institution_Score12);
	NoMedicareScore_Avg = mean(of NoMedicareScore1-NoMedicareScore12);
	PartialMedicareScore_Avg = mean(of PartialMedicareScore1-PartialMedicareScore12);
	FullMedicareScore_Avg = mean(of FullMedicareScore1-FullMedicareScore12);
RUN;


/* CHANGE 10/01/2026 (Fix 2): NewEnrolleeScore_Avg removed from the var list;
   second proc means added to check count and average score by June group */
proc means data=Merge_final_HCC_Score_ncr;
var Avg_FinalScore Institution_Score_Avg NoMedicareScore_Avg PartialMedicareScore_Avg FullMedicareScore_Avg; 
run;

*Check: average score and count by June group;
proc means data=Merge_final_HCC_Score_ncr n mean;
class Group;
var Avg_FinalScore;
run;






******Create the same avg scores for scores without HRAs;
libname nhra 'P:\avma2\j10s\HCC\Medicare Advantage HCC calc\Results V28\Results Without HRAs';
*Use existing MA HCC scores;
**Overall MA Score;
data HCC_MA_Cohort_nhra ;
set nhra.person_withouthras_&yr.;
Year = &yr.;
run;



*Merge the HCC scores with the filtered;

*Merge the HCC scores with the filtered;
/* CHANGE 10/01/2026 (Fix 2): same edits as the main MA block above
   (MA = 1 in June only, new-enrollee scoring removed, June Group added, 12-month average) */
proc sql;
create table HCC_MA_Cohort_1_nhra as
select distinct a.*, b.hkcuren, b.hkdual6, b.MA, b.Contract_Number,
b.Month1,b.Month2,b.Month3,b.Month4,b.Month5,b.Month6,b.Month7,b.Month8,b.Month9,b.Month10,b.Month11,b.Month12
from HCC_MA_Cohort_nhra a inner join mbsf_combined_1 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
where b.MA = 1;
quit;



*Merging Institutional Information to the data;
proc sql;
create table HCC_MA_Cohort_3_nhra as
select a.*, case when a.bene_id_18900=b.bene_id_18900 and a.year=b.year and b.TotalDaysInstitution>=100 then 1 else 0 end as Institution, b.TotalDaysInstitution
from HCC_MA_Cohort_1_nhra a left join Institution_3 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
order by a.bene_id_18900, a.year;
quit;


*Hierarchy of scores based on category;
data Merge_final_HCC_Score_nhra;
set HCC_MA_Cohort_3_nhra;
	array Month(*) Month1-Month12;
	array FinalScoreMonth (12) FinalScoreMonth1-FinalScoreMonth12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then FinalScoreMonth(i) = SCORE_INSTITUTIONAL;
		else if Institution = 0 and Month(i) = "Full Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBD;
		else if Institution = 0 and Month(i) = "Partial Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBD;
		else if Institution = 0 and Month(i) = "Non Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Compute a final average score over all 12 months;
	Avg_FinalScore = mean(of FinalScoreMonth1-FinalScoreMonth12);

	*June group: one group per person, used later for group-level DECI;
	length Group $2;
	if Institution = 1 then Group = "IN";
	else if hkdual6 in ("02","04","08") then Group = "FD";
	else if hkdual6 in ("01","03","05","06") then Group = "PD";
	else Group = "ND";

	*Get a score in each month for 4 categories, institutional, no medicaid, partial medicaid, full medicaid;
	array Institution_Score(12) Institution_Score1-Institution_Score12;
	array NoMedicareScore(12) NoMedicareScore1-NoMedicareScore12;
	array PartialMedicareScore(12) PartialMedicareScore1-PartialMedicareScore12;
	array FullMedicareScore(12) FullMedicareScore1-FullMedicareScore12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then Institution_Score(i) = SCORE_INSTITUTIONAL;
		if Institution = 0 and Month(i) = "Full Dual Aged" then FullMedicareScore(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FullMedicareScore(i) = SCORE_COMMUNITY_FBD;
		if Institution = 0 and Month(i) = "Partial Dual Aged" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBD;
		if Institution = 0 and Month(i) = "Non Dual Aged" then NoMedicareScore(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then NoMedicareScore(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Calculate averages of each category over 12 months;
	Institution_Score_Avg = mean(of Institution_Score1-Institution_Score12);
	NoMedicareScore_Avg = mean(of NoMedicareScore1-NoMedicareScore12);
	PartialMedicareScore_Avg = mean(of PartialMedicareScore1-PartialMedicareScore12);
	FullMedicareScore_Avg = mean(of FullMedicareScore1-FullMedicareScore12);
RUN;


/* CHANGE 10/01/2026 (Fix 2): NewEnrolleeScore_Avg removed from the var list;
   second proc means added to check count and average score by June group */
proc means data=Merge_final_HCC_Score_nhra;
var Avg_FinalScore Institution_Score_Avg NoMedicareScore_Avg PartialMedicareScore_Avg FullMedicareScore_Avg; 
run;

*Check: average score and count by June group;
proc means data=Merge_final_HCC_Score_nhra n mean;
class Group;
var Avg_FinalScore;
run;












************************************************************************************************************************************************************************
************************************************************************************************************************************************************************
************************************************************************************************************************************************************************

************************************************************ Overall TM/FFS Score ********************************************************************;

*Tailor this for FFS to flag TM Months instead of MA;
data HCC_TM_Cohort (keep=bene_id_18900 orec ltimcaid nemcaid dob sex agef score_community_na score_community_nd score_community_fba 
score_community_fbd score_community_pba score_community_pbd score_institutional score_new_enrollee score_snp_new_enrollee year);
set TM.person_&yr.;
Year = &yr.;
run;


*Limiting TM HCC score cohort only to Part A and Part B;
*Limiting TM HCC score cohort only to Part A and Part B;
/* CHANGE 10/02/2026 (Fix 3): join to cohort
   - now joins to mbsf_combined_1 (mbsf_combined_TM_1 no longer exists)
   - where b.MA = 0 added: keeps only people who are FFS in June
   - b.NewEnrollee, b.Months_TM, b.hkhmo1-12, b.hkcovst removed
   - b.MA and b.hkdual6 added: June status and June dual status */
proc sql;
create table HCC_TM_Cohort_1 as
select distinct a.*, b.hkcuren, b.hkdual6, b.MA,
b.Month1,b.Month2,b.Month3,b.Month4,b.Month5,b.Month6,b.Month7,b.Month8,b.Month9,b.Month10,b.Month11,b.Month12
from HCC_TM_Cohort a inner join mbsf_combined_1 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
where b.MA = 0;
quit;



proc sql;
create table HCC_TM_Cohort_2 as
select a.*, case when a.bene_id_18900=b.bene_id_18900 and a.year=b.year and b.TotalDaysInstitution>=100 then 1 else 0 end as Institution, b.TotalDaysInstitution
from HCC_TM_Cohort_1 a left join Institution_3 b on (a.bene_id_18900=b.bene_id_18900 and a.year=b.year)
order by a.bene_id_18900, a.year;
quit;


*Hierarchy of scores based on category;
data Merge_final_HCC_Score_TM;
set HCC_TM_Cohort_2;
	array Month(*) Month1-Month12;
	array FinalScoreMonth (12) FinalScoreMonth1-FinalScoreMonth12;

	/* CHANGE 10/02/2026 (Fix 3): scoring hierarchy
	   - SCORE_NEW_ENROLLEE line removed: new enrollees are no longer in the cohort
	   - "NewEnrollee = 0 and" removed from every line: the variable no longer exists
	   Order is now: institutional first, then the community segment for that month */
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then FinalScoreMonth(i) = SCORE_INSTITUTIONAL;
		else if Institution = 0 and Month(i) = "Full Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_FBD;
		else if Institution = 0 and Month(i) = "Partial Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_PBD;
		else if Institution = 0 and Month(i) = "Non Dual Aged" then FinalScoreMonth(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then FinalScoreMonth(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	/* Avg_FinalScore is now the average over all 12 months */
	Avg_FinalScore = mean(of FinalScoreMonth1-FinalScoreMonth12);

	/* CHANGE 10/02/2026 (Fix 3): June group, one per person
	   IN = institutional (100+ days); otherwise FD / PD / ND from June dual status (hkdual6).
	   Same rule as the MA side. Used later for group-level DECI (Issue 1). */
	length Group $2;
	if Institution = 1 then Group = "IN";
	else if hkdual6 in ("02","04","08") then Group = "FD";
	else if hkdual6 in ("01","03","05","06") then Group = "PD";
	else Group = "ND";

	*Get a score in each month for 4 categories, institutional, no medicaid, partial medicaid, full medicaid;
	/* CHANGE 10/02/2026 (Fix 3): NewEnrolleeScore array and NewEnrolleeScore_Avg removed */
	array Institution_Score(12) Institution_Score1-Institution_Score12;
	array NoMedicareScore(12) NoMedicareScore1-NoMedicareScore12;
	array PartialMedicareScore(12) PartialMedicareScore1-PartialMedicareScore12;
	array FullMedicareScore(12) FullMedicareScore1-FullMedicareScore12;
	do i=1 to dim(Month);
		if Institution = 1 and Month(i) ^= "" then Institution_Score(i) = SCORE_INSTITUTIONAL;
		if Institution = 0 and Month(i) = "Full Dual Aged" then FullMedicareScore(i) = SCORE_COMMUNITY_FBA;
		else if Institution = 0 and Month(i) = "Full Dual Disabled" then FullMedicareScore(i) = SCORE_COMMUNITY_FBD;
		if Institution = 0 and Month(i) = "Partial Dual Aged" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBA;
		else if Institution = 0 and Month(i) = "Partial Dual Disabled" then PartialMedicareScore(i) = SCORE_COMMUNITY_PBD;
		if Institution = 0 and Month(i) = "Non Dual Aged" then NoMedicareScore(i) = SCORE_COMMUNITY_NA;
		else if Institution = 0 and Month(i) = "Non Dual Disabled" then NoMedicareScore(i) = SCORE_COMMUNITY_ND;
	end;
	drop i;

	*Calculate averages of each category over 12 months;
	Institution_Score_Avg = mean(of Institution_Score1-Institution_Score12);
	NoMedicareScore_Avg = mean(of NoMedicareScore1-NoMedicareScore12);
	PartialMedicareScore_Avg = mean(of PartialMedicareScore1-PartialMedicareScore12);
	FullMedicareScore_Avg = mean(of FullMedicareScore1-FullMedicareScore12);
RUN;

/* CHANGE 10/02/2026 (Fix 3): NewEnrolleeScore_Avg removed from the var list;
   second proc means added to check count and average score by June group */
proc means data=Merge_final_HCC_Score_TM;
var Avg_FinalScore Institution_Score_Avg NoMedicareScore_Avg PartialMedicareScore_Avg FullMedicareScore_Avg; 
run;

proc means data=Merge_final_HCC_Score_TM n mean;
class Group;
var Avg_FinalScore;
run;

%global intercept TM_V28_Avg_Num_&yr;

***Adding a TM macro for FFS numerator national average for the year;
proc means data= Merge_final_HCC_Score_TM noprint;
var Avg_FinalScore;
output out = mean_AvgFinalScore mean = TM_Avg_Numerator;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select TM_Avg_Numerator into :TM_V28_Avg_Num_&yr. trimmed
    from mean_AvgFinalScore;
quit;


%PUT &&TM_V28_Avg_Num_&yr..;















*******************************************************DENOMINATOR**********************************************************************;





*************************************************************************************************************************************;
*************************************************************************************************************************************;
*************************************************************************************************************************************;
******************************Calculating the new deci method denominator;*********************************************************;


PROC CONTENTS DATA = CLAIMS.HK100ANN_BID_&yr.
OUT=VAR_NAMES(KEEP = NAME LABEL);
RUN; 



/* CHANGE 10/02/2026 (Fix 4): Part D payments (hkcu_ptd_mdcr) removed from the payment list.
   CMS-HCC scores predict Part A and B spending only, so the demographic model should too.
   The %put below should now list 17 columns, without hkcu_ptd_mdcr. */
proc sql noprint;
   select name
   into :columns_to_keep separated by ' '   /* Create macro variable */
   from VAR_NAMES
   WHERE label like '%payments' and name like '%mdcr'
     and upcase(name) ne 'HKCU_PTD_MDCR';
quit;

%put &columns_to_keep;

**Choosing duality status based on the 6th month as is done in "Kronick R, Chua FM, Krauss R, Johnson L, Waldo D. Are fewer diagnoses better? Assessing a proposal to improve
the Medicare Advantage payment system. Health Aff (Millwood). 2025";
%macro TotalPayments (yr=);

/* CHANGE 10/02/2026 (Fix 4): this step now only reads payments and demographics.
   Removed from here: the cohort filters, the 12-month MA loop (it kept only the December value),
   ContractID/PlanID and the NewEnrollee flag. The cohort and the MA flag now come from
   mbsf_combined_1 in the next step. */
data totalpayments_&yr.;
set claims.hk100ann_bid_&yr. (keep = &columns_to_keep bene_id_18900 hkstate hksex hkage hkdual6);
TotalPayments = sum(of &columns_to_keep);
Year = &yr.;
run;

/* CHANGE 10/02/2026 (Fix 4): one cohort for numerator and denominator.
   Inner join to mbsf_combined_1 keeps the same people as the numerator:
   Part A and B all year, no ESRD, no hospice, no new enrollees, no employer (E) contracts in June.
   MA (1 = MA in June, 0 = FFS in June) and Contract_Number (June contract) come from Fix 1. */
proc sql;
create table totalpayments_&yr._1 as
select a.*, b.MA, b.Contract_Number
from totalpayments_&yr. a inner join mbsf_combined_1 b
on (a.bene_id_18900=b.bene_id_18900 and a.Year=b.Year);
quit;

data totalpayments_&yr._1;
set totalpayments_&yr._1;

/* June dual status (same rule as before, moved here from the first step).
   Keep these three lines above the age/sex lines: a later step keeps FullDual--IN_Payment by position. */
if hkdual6 in ("02","04","08") then FullDual = 1; else FullDual = 0;
if hkdual6 in ("01", "03", "05", "06") then PartialDual = 1; else PartialDual = 0;
if FullDual = 0 and PartialDual = 0 then NonDual = 1; else NonDual = 0;

if hksex = 2 and hkage>0 and hkage <= 34 then F0_34 = 1; else F0_34 = 0;
if hksex = 2 and hkage>=35 and hkage <= 44 then F35_44 = 1; else F35_44 = 0;
if hksex = 2 and hkage>=45 and hkage <= 54 then F45_54 = 1; else F45_54 = 0;
if hksex = 2 and hkage>=55 and hkage <= 59 then F55_59 = 1; else F55_59 = 0;
if hksex = 2 and hkage>=60 and hkage <= 64 then F60_64 = 1; else F60_64 = 0;
if hksex = 2 and hkage>=65 and hkage <= 69 then F65_69 = 1; else F65_69 = 0;
if hksex = 2 and hkage>=70 and hkage <= 74 then F70_74 = 1; else F70_74 = 0;
if hksex = 2 and hkage>=75 and hkage <= 79 then F75_79 = 1; else F75_79 = 0;
if hksex = 2 and hkage>=80 and hkage <= 84 then F80_84 = 1; else F80_84 = 0;
if hksex = 2 and hkage>=85 and hkage <= 89 then F85_89 = 1; else F85_89 = 0;
if hksex = 2 and hkage>=90 and hkage <= 94 then F90_94 = 1; else F90_94 = 0;
if hksex = 2 and hkage>=95 then F95_GT = 1; else F95_GT = 0;
if hksex = 1 and hkage>0 and hkage <= 34 then M0_34 = 1; else M0_34 = 0;
if hksex = 1 and hkage>=35 and hkage <= 44 then M35_44 = 1; else M35_44 = 0;
if hksex = 1 and hkage>=45 and hkage <= 54 then M45_54 = 1; else M45_54 = 0;
if hksex = 1 and hkage>=55 and hkage <= 59 then M55_59 = 1; else M55_59 = 0;
if hksex = 1 and hkage>=60 and hkage <= 64 then M60_64 = 1; else M60_64 = 0;
if hksex = 1 and hkage>=65 and hkage <= 69 then M65_69 = 1; else M65_69 = 0;
if hksex = 1 and hkage>=70 and hkage <= 74 then M70_74 = 1; else M70_74 = 0;
if hksex = 1 and hkage>=75 and hkage <= 79 then M75_79 = 1; else M75_79 = 0;
if hksex = 1 and hkage>=80 and hkage <= 84 then M80_84 = 1; else M80_84 = 0;
if hksex = 1 and hkage>=85 and hkage <= 89 then M85_89 = 1; else M85_89 = 0;
if hksex = 1 and hkage>=90 and hkage <= 94 then M90_94 = 1; else M90_94 = 0;
if hksex = 1 and hkage>=95 then M95_GT = 1; else M95_GT = 0;
run;

/* CHANGE 10/02/2026 (Fix 4): institutional cutoff changed from >100 to >=100 days,
   so it matches the numerator. Institution_3 is the table built near the top of the program. */
proc sql;
create table TotalPayments_&yr._2 as
select a.*, case when a.bene_id_18900=b.bene_id_18900 and a.year=b.year and b.TotalDaysInstitution>=100 then 1 else 0 end as Institution, b.TotalDaysInstitution
from totalpayments_&yr._1 a left join Institution_3 b on (a.bene_id_18900=b.bene_id_18900 and &yr.=b.year);
quit;


/* Cell indicators and payments for the 4 groups (FullDual, PartialDual, NonDual, Institution),
   split into the MA and TM datasets */
data MA_TotalPayments_&yr._3 TM_TotalPayments_&yr._3;
set TotalPayments_&yr._2;

/* CHANGE 10/02/2026 (Fix 4): one group per person.
   Institutional people are taken out of the dual groups, so nobody is counted twice.
   Before: an institutional full dual was counted in both IN and FD. */
if Institution = 1 then do;
	FullDual = 0; PartialDual = 0; NonDual = 0;
end;

/* June group, same rule and same codes as the numerator (Fix 2 and Fix 3).
   Used later for group-level DECI (Issue 1). */
length Group $2;
if Institution = 1 then Group = "IN";
else if FullDual = 1 then Group = "FD";
else if PartialDual = 1 then Group = "PD";
else Group = "ND";

if  FullDual = 1 and F0_34 = 1 then FD_F0_34 = 1; else FD_F0_34 = .;
if  FullDual = 1 and F35_44 = 1 then FD_F35_44 = 1; else FD_F35_44 = .;
if  FullDual = 1 and F45_54 = 1 then FD_F45_54 = 1; else FD_F45_54 = .;
if  FullDual = 1 and F55_59 = 1 then FD_F55_59 = 1; else FD_F55_59 = .;
if  FullDual = 1 and F60_64 = 1 then FD_F60_64 = 1; else FD_F60_64 = .;
if  FullDual = 1 and F65_69 = 1 then FD_F65_69 = 1; else FD_F65_69 = .;
if  FullDual = 1 and F70_74 = 1 then FD_F70_74 = 1; else FD_F70_74 = .;
if  FullDual = 1 and F75_79 = 1 then FD_F75_79 = 1; else FD_F75_79 = .;
if  FullDual = 1 and F80_84 = 1 then FD_F80_84 = 1; else FD_F80_84 = .;
if  FullDual = 1 and F85_89 = 1 then FD_F85_89 = 1; else FD_F85_89 = .;
if  FullDual = 1 and F90_94 = 1 then FD_F90_94 = 1; else FD_F90_94 = .;
if  FullDual = 1 and F95_GT = 1 then FD_F95_GT = 1; else FD_F95_GT = .;
if  FullDual = 1 and M0_34 = 1 then FD_M0_34 = 1; else FD_M0_34 = .;
if  FullDual = 1 and M35_44 = 1 then FD_M35_44 = 1; else FD_M35_44 = .;
if  FullDual = 1 and M45_54 = 1 then FD_M45_54 = 1; else FD_M45_54 = .;
if  FullDual = 1 and M55_59 = 1 then FD_M55_59 = 1; else FD_M55_59 = .;
if  FullDual = 1 and M60_64 = 1 then FD_M60_64 = 1; else FD_M60_64 = .;
if  FullDual = 1 and M65_69 = 1 then FD_M65_69 = 1; else FD_M65_69 = .;
if  FullDual = 1 and M70_74 = 1 then FD_M70_74 = 1; else FD_M70_74 = .;
if  FullDual = 1 and M75_79 = 1 then FD_M75_79 = 1; else FD_M75_79 = .;
if  FullDual = 1 and M80_84 = 1 then FD_M80_84 = 1; else FD_M80_84 = .;
if  FullDual = 1 and M85_89 = 1 then FD_M85_89 = 1; else FD_M85_89 = .;
if  FullDual = 1 and M90_94 = 1 then FD_M90_94 = 1; else FD_M90_94 = .;
if  FullDual = 1 and M95_GT = 1 then FD_M95_GT = 1; else FD_M95_GT = .;

if  PartialDual = 1 and F0_34 = 1 then PD_F0_34 = 1; else PD_F0_34 = .;
if  PartialDual = 1 and F35_44 = 1 then PD_F35_44 = 1; else PD_F35_44 = .;
if  PartialDual = 1 and F45_54 = 1 then PD_F45_54 = 1; else PD_F45_54 = .;
if  PartialDual = 1 and F55_59 = 1 then PD_F55_59 = 1; else PD_F55_59 = .;
if  PartialDual = 1 and F60_64 = 1 then PD_F60_64 = 1; else PD_F60_64 = .;
if  PartialDual = 1 and F65_69 = 1 then PD_F65_69 = 1; else PD_F65_69 = .;
if  PartialDual = 1 and F70_74 = 1 then PD_F70_74 = 1; else PD_F70_74 = .;
if  PartialDual = 1 and F75_79 = 1 then PD_F75_79 = 1; else PD_F75_79 = .;
if  PartialDual = 1 and F80_84 = 1 then PD_F80_84 = 1; else PD_F80_84 = .;
if  PartialDual = 1 and F85_89 = 1 then PD_F85_89 = 1; else PD_F85_89 = .;
if  PartialDual = 1 and F90_94 = 1 then PD_F90_94 = 1; else PD_F90_94 = .;
if  PartialDual = 1 and F95_GT = 1 then PD_F95_GT = 1; else PD_F95_GT = .;
if  PartialDual = 1 and M0_34 = 1 then PD_M0_34 = 1; else PD_M0_34 = .;
if  PartialDual = 1 and M35_44 = 1 then PD_M35_44 = 1; else PD_M35_44 = .;
if  PartialDual = 1 and M45_54 = 1 then PD_M45_54 = 1; else PD_M45_54 = .;
if  PartialDual = 1 and M55_59 = 1 then PD_M55_59 = 1; else PD_M55_59 = .;
if  PartialDual = 1 and M60_64 = 1 then PD_M60_64 = 1; else PD_M60_64 = .;
if  PartialDual = 1 and M65_69 = 1 then PD_M65_69 = 1; else PD_M65_69 = .;
if  PartialDual = 1 and M70_74 = 1 then PD_M70_74 = 1; else PD_M70_74 = .;
if  PartialDual = 1 and M75_79 = 1 then PD_M75_79 = 1; else PD_M75_79 = .;
if  PartialDual = 1 and M80_84 = 1 then PD_M80_84 = 1; else PD_M80_84 = .;
if  PartialDual = 1 and M85_89 = 1 then PD_M85_89 = 1; else PD_M85_89 = .;
if  PartialDual = 1 and M90_94 = 1 then PD_M90_94 = 1; else PD_M90_94 = .;
if  PartialDual = 1 and M95_GT = 1 then PD_M95_GT = 1; else PD_M95_GT = .;

if  NonDual = 1 and F0_34 = 1 then ND_F0_34 = 1; else ND_F0_34 = .;
if  NonDual = 1 and F35_44 = 1 then ND_F35_44 = 1; else ND_F35_44 = .;
if  NonDual = 1 and F45_54 = 1 then ND_F45_54 = 1; else ND_F45_54 = .;
if  NonDual = 1 and F55_59 = 1 then ND_F55_59 = 1; else ND_F55_59 = .;
if  NonDual = 1 and F60_64 = 1 then ND_F60_64 = 1; else ND_F60_64 = .;
if  NonDual = 1 and F65_69 = 1 then ND_F65_69 = 1; else ND_F65_69 = .;
if  NonDual = 1 and F70_74 = 1 then ND_F70_74 = 1; else ND_F70_74 = .;
if  NonDual = 1 and F75_79 = 1 then ND_F75_79 = 1; else ND_F75_79 = .;
if  NonDual = 1 and F80_84 = 1 then ND_F80_84 = 1; else ND_F80_84 = .;
if  NonDual = 1 and F85_89 = 1 then ND_F85_89 = 1; else ND_F85_89 = .;
if  NonDual = 1 and F90_94 = 1 then ND_F90_94 = 1; else ND_F90_94 = .;
if  NonDual = 1 and F95_GT = 1 then ND_F95_GT = 1; else ND_F95_GT = .;
if  NonDual = 1 and M0_34 = 1 then ND_M0_34 = 1; else ND_M0_34 = .;
if  NonDual = 1 and M35_44 = 1 then ND_M35_44 = 1; else ND_M35_44 = .;
if  NonDual = 1 and M45_54 = 1 then ND_M45_54 = 1; else ND_M45_54 = .;
if  NonDual = 1 and M55_59 = 1 then ND_M55_59 = 1; else ND_M55_59 = .;
if  NonDual = 1 and M60_64 = 1 then ND_M60_64 = 1; else ND_M60_64 = .;
if  NonDual = 1 and M65_69 = 1 then ND_M65_69 = 1; else ND_M65_69 = .;
if  NonDual = 1 and M70_74 = 1 then ND_M70_74 = 1; else ND_M70_74 = .;
if  NonDual = 1 and M75_79 = 1 then ND_M75_79 = 1; else ND_M75_79 = .;
if  NonDual = 1 and M80_84 = 1 then ND_M80_84 = 1; else ND_M80_84 = .;
if  NonDual = 1 and M85_89 = 1 then ND_M85_89 = 1; else ND_M85_89 = .;
if  NonDual = 1 and M90_94 = 1 then ND_M90_94 = 1; else ND_M90_94 = .;
if  NonDual = 1 and M95_GT = 1 then ND_M95_GT = 1; else ND_M95_GT = .;

if  Institution = 1 and F0_34 = 1 then IN_F0_34 = 1; else IN_F0_34 = .;
if  Institution = 1 and F35_44 = 1 then IN_F35_44 = 1; else IN_F35_44 = .;
if  Institution = 1 and F45_54 = 1 then IN_F45_54 = 1; else IN_F45_54 = .;
if  Institution = 1 and F55_59 = 1 then IN_F55_59 = 1; else IN_F55_59 = .;
if  Institution = 1 and F60_64 = 1 then IN_F60_64 = 1; else IN_F60_64 = .;
if  Institution = 1 and F65_69 = 1 then IN_F65_69 = 1; else IN_F65_69 = .;
if  Institution = 1 and F70_74 = 1 then IN_F70_74 = 1; else IN_F70_74 = .;
if  Institution = 1 and F75_79 = 1 then IN_F75_79 = 1; else IN_F75_79 = .;
if  Institution = 1 and F80_84 = 1 then IN_F80_84 = 1; else IN_F80_84 = .;
if  Institution = 1 and F85_89 = 1 then IN_F85_89 = 1; else IN_F85_89 = .;
if  Institution = 1 and F90_94 = 1 then IN_F90_94 = 1; else IN_F90_94 = .;
if  Institution = 1 and F95_GT = 1 then IN_F95_GT = 1; else IN_F95_GT = .;
if  Institution = 1 and M0_34 = 1 then IN_M0_34 = 1; else IN_M0_34 = .;
if  Institution = 1 and M35_44 = 1 then IN_M35_44 = 1; else IN_M35_44 = .;
if  Institution = 1 and M45_54 = 1 then IN_M45_54 = 1; else IN_M45_54 = .;
if  Institution = 1 and M55_59 = 1 then IN_M55_59 = 1; else IN_M55_59 = .;
if  Institution = 1 and M60_64 = 1 then IN_M60_64 = 1; else IN_M60_64 = .;
if  Institution = 1 and M65_69 = 1 then IN_M65_69 = 1; else IN_M65_69 = .;
if  Institution = 1 and M70_74 = 1 then IN_M70_74 = 1; else IN_M70_74 = .;
if  Institution = 1 and M75_79 = 1 then IN_M75_79 = 1; else IN_M75_79 = .;
if  Institution = 1 and M80_84 = 1 then IN_M80_84 = 1; else IN_M80_84 = .;
if  Institution = 1 and M85_89 = 1 then IN_M85_89 = 1; else IN_M85_89 = .;
if  Institution = 1 and M90_94 = 1 then IN_M90_94 = 1; else IN_M90_94 = .;
if  Institution = 1 and M95_GT = 1 then IN_M95_GT = 1; else IN_M95_GT = .;


if MA = 1 then totalpayments = .; else totalpayments = totalpayments;
if FullDual = 1 then FD_Payment = TotalPayments;
if PartialDual = 1 then PD_Payment = TotalPayments;
if NonDual = 1 then ND_Payment = TotalPayments;
if Institution = 1 then IN_Payment = TotalPayments;

if MA = 1 then output MA_TotalPayments_&yr._3;
else output TM_TotalPayments_&yr._3;

run;


%mend;

%TotalPayments (yr=&yr.);






***Getting the averages for each category;
***********************************************************************************************************************************************;





***Getting the averages for each category;

proc means data=MA_TotalPayments_&yr._3 mean noprint;
    var FD: 
		PD:
		ND:
		IN:;
    output out=means_output mean= n= /autoname;
run; 
/**/
*Transpose the counts;
proc transpose data=means_output 
               out=Covariate_Freq_MA (rename=(_NAME_=Variable COL1=Count));
    var FD_F0_34_N--FD_M95_GT_N
		PD_F0_34_N--PD_M95_GT_N
		ND_F0_34_N--ND_M95_GT_N
		IN_F0_34_N--IN_M95_GT_N;
run;


data Covariate_Freq_MA_1_&yr.;
set Covariate_Freq_MA;
Group = substr(Variable, 1,2);
Age_Sex_Cat = substr(Variable, 4, length(Variable)-5);
run;

**Do this for TM now;
proc means data=TM_TotalPayments_&yr._3 mean noprint;
    var FD: 
		PD:
		ND:
		IN:;
    output out=means_output mean= n= /autoname;
run; 
/**/
*Transpose the counts;
proc transpose data=means_output 
               out=Covariate_Freq_TM (rename=(_NAME_=Variable COL1=Count));
    var FD_F0_34_N--FD_M95_GT_N
		PD_F0_34_N--PD_M95_GT_N
		ND_F0_34_N--ND_M95_GT_N
		IN_F0_34_N--IN_M95_GT_N;
run;


data Covariate_Freq_TM_1_&yr.;
set Covariate_Freq_TM;
Group = substr(Variable, 1,2);
Age_Sex_Cat = substr(Variable, 4, length(Variable)-5);
run;







*Just test for Full Dual first;
ods output ParameterEstimates=FullDual_Model_TM_&yr.;
proc glm data = TM_TotalPayments_&yr._3;
model TotalPayments = FullDual*F0_34 FullDual*F35_44 FullDual*F45_54 FullDual*F55_59 FullDual*F60_64 FullDual*F65_69 FullDual*F70_74 FullDual*F75_79 FullDual*F80_84 
FullDual*F85_89 FullDual*F90_94 FullDual*F95_GT FullDual*M0_34 FullDual*M35_44 FullDual*M45_54 FullDual*M55_59 FullDual*M60_64 FullDual*M65_69 FullDual*M70_74 FullDual*M75_79 
FullDual*M80_84 FullDual*M85_89 FullDual*M90_94 FullDual*M95_GT / solution;
store out = mymodel;
/*output out=predicted_data_MA_2021_FD predicted=predicted_spend;*/
run;
quit;


%global intercept meanFD_TM_&yr;

proc sql noprint;
    select Estimate into :intercept from FullDual_Model_TM_&yr.
    where Parameter = "Intercept";
quit;

proc means data= TM_TotalPayments_&yr._3;
var FD_Payment;
output out = mean_FD mean = mean_FD_Payment_&yr.;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select mean_FD_Payment_&yr. into :meanFD_TM_&yr. trimmed
    from mean_FD;
quit;

%put &&meanFD_TM_&yr;



/* Create a new dataset with adjusted estimates */
data FullDual_Model_TM_&yr._1 (keep = variable AdjustedEstimate Avg_Payment_Cat Group);
    set FullDual_Model_TM_&yr.;
    /* For non-intercept rows, calculate adjusted coefficient = intercept + coefficient */
    if Parameter ^= "Intercept" then AdjustedEstimate = &intercept + Estimate;
    else AdjustedEstimate = Estimate;  /* Optionally, keep the intercept as is */
	variable = substr(Parameter, 10, length(Parameter));
	Avg_Payment_Cat = AdjustedEstimate/&&meanFD_TM_&yr..;
	Group = "FD";
	if parameter ^= "Intercept" then output;
run;



proc means data = FullDual_Model_TM_&yr._1;
var Avg_Payment_Cat;
run;




ods output ParameterEstimates=PartialDual_Model_TM_&yr.;
proc glm data = TM_TotalPayments_&yr._3;
model TotalPayments = PartialDual*F0_34 PartialDual*F35_44 PartialDual*F45_54 PartialDual*F55_59 PartialDual*F60_64 PartialDual*F65_69 PartialDual*F70_74 PartialDual*F75_79 PartialDual*F80_84 
PartialDual*F85_89 PartialDual*F90_94 PartialDual*F95_GT PartialDual*M0_34 PartialDual*M35_44 PartialDual*M45_54 PartialDual*M55_59 PartialDual*M60_64 PartialDual*M65_69 PartialDual*M70_74 PartialDual*M75_79 
PartialDual*M80_84 PartialDual*M85_89 PartialDual*M90_94 PartialDual*M95_GT / solution;
store out = mymodel;
/*output out=predicted_data_MA_2021_FD predicted=predicted_spend;*/
run;
quit;

%global intercept meanPD_TM_&yr;

proc sql noprint;
    select Estimate into :intercept from PartialDual_Model_TM_&yr.
    where Parameter = "Intercept";
quit;

proc means data= TM_TotalPayments_&yr._3;
var PD_Payment;
output out = mean_PD_&yr. mean = mean_PD_&yr.;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select mean_PD_&yr. into :meanPD_TM_&yr. trimmed
    from mean_PD_&yr.;
quit;

%PUT &&meanPD_TM_&yr..;

/* Create a new dataset with adjusted estimates */
data PartialDual_Model_TM_&yr._1 (keep = variable AdjustedEstimate Avg_Payment_Cat Group);
    set PartialDual_Model_TM_&yr.;
    /* For non-intercept rows, calculate adjusted coefficient = intercept + coefficient */
    if Parameter ^= "Intercept" then AdjustedEstimate = &intercept + Estimate;
    else AdjustedEstimate = Estimate;  /* Optionally, keep the intercept as is */
	variable = substr(Parameter, 13, length(Parameter));
	Avg_Payment_Cat = AdjustedEstimate/&&meanPD_TM_&yr..;
	Group = "PD";
	if parameter ^= "Intercept" then output;
run;

proc means data = PartialDual_Model_TM_&yr._1;
var Avg_Payment_Cat;
run;




ods output ParameterEstimates=NonDual_Model_TM_&yr.;
proc glm data = TM_TotalPayments_&yr._3;
model TotalPayments = NonDual*F0_34 NonDual*F35_44 NonDual*F45_54 NonDual*F55_59 NonDual*F60_64 NonDual*F65_69 NonDual*F70_74 NonDual*F75_79 NonDual*F80_84 
NonDual*F85_89 NonDual*F90_94 NonDual*F95_GT NonDual*M0_34 NonDual*M35_44 NonDual*M45_54 NonDual*M55_59 NonDual*M60_64 NonDual*M65_69 NonDual*M70_74 NonDual*M75_79 
NonDual*M80_84 NonDual*M85_89 NonDual*M90_94 NonDual*M95_GT / solution;
store out = mymodel;
output out=predicted_data_MA_&yr._FD predicted=predicted_spend;
run;
quit;

%global intercept meanND_TM_&yr;

proc sql noprint;
    select Estimate into :intercept from NonDual_Model_TM_&yr.
    where Parameter = "Intercept";
quit;

proc means data= TM_TotalPayments_&yr._3;
var ND_Payment;
output out = mean_ND_&yr. mean = mean_ND_Payment_&yr.;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select mean_ND_Payment_&yr. into :meanND_TM_&yr. trimmed
    from mean_ND_&yr.;
quit;


%PUT &&meanND_TM_&yr..;

/* Create a new dataset with adjusted estimates */
data NonDual_Model_TM_&yr._1 (keep = variable AdjustedEstimate Avg_Payment_Cat Group);
    set NonDual_Model_TM_&yr.;
    /* For non-intercept rows, calculate adjusted coefficient = intercept + coefficient */
    if Parameter ^= "Intercept" then AdjustedEstimate = &intercept + Estimate;
    else AdjustedEstimate = Estimate;  /* Optionally, keep the intercept as is */
	variable = substr(Parameter, 9, length(Parameter));
	Avg_Payment_Cat = AdjustedEstimate/&&meanND_TM_&yr..;
	Group = "ND";
	if parameter ^= "Intercept" then output;
run;

proc means data = NonDual_Model_TM_&yr._1;
var Avg_Payment_Cat;
run;



ods output ParameterEstimates=Institution_Model_TM_&yr.;
proc glm data = TM_TotalPayments_&yr._3;
model TotalPayments = Institution*F0_34 Institution*F35_44 Institution*F45_54 Institution*F55_59 Institution*F60_64 Institution*F65_69 Institution*F70_74 Institution*F75_79 Institution*F80_84 
Institution*F85_89 Institution*F90_94 Institution*F95_GT Institution*M0_34 Institution*M35_44 Institution*M45_54 Institution*M55_59 Institution*M60_64 Institution*M65_69 Institution*M70_74 Institution*M75_79 
Institution*M80_84 Institution*M85_89 Institution*M90_94 Institution*M95_GT / solution;
store out = mymodel;
/*output out=predicted_data_MA_2021_FD predicted=predicted_spend;*/
run;
quit;

%global intercept meanI_TM_&yr;

proc sql noprint;
    select Estimate into :intercept from Institution_Model_TM_&yr.
    where Parameter = "Intercept";
quit;

proc means data= TM_TotalPayments_&yr._3;
var IN_Payment;
output out = mean_I_&yr. mean = mean_I_Payment_&yr.;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select mean_I_Payment_&yr. into :meanI_TM_&yr. trimmed
    from mean_I_&yr.;
quit;

%PUT &&meanI_TM_&yr..;

/* Create a new dataset with adjusted estimates */
data Institution_Model_TM_&yr._1 (keep = variable AdjustedEstimate Avg_Payment_Cat Group);
    set Institution_Model_TM_&yr.;
    /* For non-intercept rows, calculate adjusted coefficient = intercept + coefficient */
    if Parameter ^= "Intercept" then AdjustedEstimate = &intercept + Estimate;
    else AdjustedEstimate = Estimate;  /* Optionally, keep the intercept as is */
	variable = substr(Parameter, 13, length(Parameter));
	Avg_Payment_Cat = AdjustedEstimate/&&meanI_TM_&yr..;
	Group = "IN";
	if parameter ^= "Intercept" then output;
run;

proc means data = Institution_Model_TM_&yr._1;
var Avg_Payment_Cat;
run;




*Combine all the regression estimates along with their groups for TM;
data Combine_Models_&yr.;
set FullDual_Model_TM_&yr._1 PartialDual_Model_TM_&yr._1 NonDual_Model_TM_&yr._1 Institution_Model_TM_&yr._1;
run;


libname proj 'P:\avma1\j10s\HCCs MA vs TM';
*Add in the counts of enrollment in each of these categories for TM;
proc sql;
create table Combine_Models_w_Enrollment_&yr. as
select a.*, b.Count as Count_TM, c.Count as Count_MA , &yr. as Year
from Combine_Models_&yr. a left join Covariate_Freq_TM_1_&yr. b on (a.variable=b.Age_Sex_Cat and a.Group=b.Group)
left join Covariate_Freq_MA_1_&yr. c on (a.variable=c.Age_Sex_Cat and a.Group=c.Group);
quit;


%global intercept TM_V28_Avg_Denom_&yr;

**Calculating average denominator for TM;
proc sql;
create table National_FFS_Denominator as
select Year, Group, sum(Avg_Payment_Cat*Count_TM)/sum(Count_TM) as WeightedMean,
sum(Count_TM) as TotalEnrollmentTM
from Combine_Models_w_Enrollment_&yr.
group by Year, Group
order by Year, Group;
quit;

proc sql;
create table National_FFS_Denominator_2 as
select Year, sum(WeightedMean*TotalEnrollmentTM)/sum(TotalEnrollmentTM) as DenominatorFFS
from National_FFS_Denominator
group by Year;
quit;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select DenominatorFFS into :TM_V28_Avg_Denom_&yr. trimmed
    from National_FFS_Denominator_2;
quit;


%PUT &&TM_V28_Avg_Denom_&yr..;






******Caclulating contract level deci scores;
/* CHANGE 10/02/2026 (Fix 5): MA_TotalPayments_2023_4 removed.
   That step looped over hkccontr01-12 and assigned the contract held in 6 or more months.
   Contract_Number is now the June contract (hkccontr06), set in Fix 1 and carried into
   MA_TotalPayments_2023_3 by the %TotalPayments macro, so the loop is no longer needed. */

/* CHANGE 10/02/2026 (Fix 5): now reads MA_TotalPayments_2023_3 directly.
   "0" added to the filter as a safeguard (0 also means no contract).
   Group is kept as well: it sits inside the FullDual--IN_Payment range. */
data MA_TotalPayments_Final_1 (keep = Contract_Number bene_id_18900 Year FullDual--IN_Payment);
set MA_TotalPayments_&yr._3;
where Contract_Number not in ("N", "0", "") and MA = 1;
run;

/* CHANGE 10/02/2026 (Fix 5): check. Row count should equal the MA = 1 count from Fix 1. */
proc sql;
select count(*) as MA_People, count(distinct Contract_Number) as Contracts
from MA_TotalPayments_Final_1;
quit;


proc sort data = MA_TotalPayments_Final_1 out = MA_TotalPayments_Final_2;
by Contract_Number;
run;


proc means data=MA_TotalPayments_Final_2 mean noprint;
	class Contract_Number;
    var FD: 
		PD:
		ND:
		IN:;
    output out=means_output_by_MA_Contr mean= n= /autoname;
run; 

proc transpose data=means_output_by_MA_Contr 
               out=Covariate_Freq_MA_by_Contr_&yr. (rename=(_NAME_=Variable COL1=Count));
	by Contract_Number;
    var FD_F0_34_N--FD_M95_GT_N
		PD_F0_34_N--PD_M95_GT_N
		ND_F0_34_N--ND_M95_GT_N
		IN_F0_34_N--IN_M95_GT_N;
run;

data Covariate_Freq_MA_by_Contr_&yr.;
set Covariate_Freq_MA_by_Contr_&yr.;
Group = substr(Variable, 1,2);
Age_Sex_Cat = substr(Variable, 4, length(Variable)-5);
if Contract_Number ^= "" then output;
run;


proc sql;
create table CombineModels_wEnroll_Contr_&yr. as
select a.*, c.Count as Count_MA, c.Age_Sex_Cat , &yr. as Year, Contract_Number as ContractNumber
from Combine_Models_&yr. a left join Covariate_Freq_MA_by_Contr_&yr. c on (a.variable=c.Age_Sex_Cat and a.Group=c.Group)
order by c.Contract_Number, c.Age_Sex_Cat;
quit;



/* CHANGE 10/02/2026 (Fix 6): group-level DECI (Issue 1, MedPAC revised method).
   Before: one pooled ratio per contract, (contract HCC / all-FFS HCC) / (contract demo / all-FFS demo).
   Now: that ratio is calculated within each June group (IN, FD, PD, ND) against FFS people in the
   same group, and the four group DECIs are combined using the contract's own group mix. */

/* Step 1: MA demographic average by contract AND group (was by contract only) */
proc sql;
create table MA_Denom_by_Contract as
select ContractNumber, Group, sum(Count_MA) as TotalBenes,
sum(Avg_Payment_Cat * Count_MA)/sum(Count_MA) as MA_Demo
from CombineModels_wEnroll_Contr_&yr.
where ContractNumber ne ""
group by ContractNumber, Group
having sum(Count_MA) > 0
order by ContractNumber, Group;
quit;

/* Step 2: MA numerator, one row per person.
   Contract_Number and Group now come straight from Merge_final_HCC_Score (June contract, June group).
   The join to MA_TotalPayments_Final_1 and the Months_MA > 5 filter are removed. */
proc sql;
create table MA_Numerator_w_Contract as
select bene_id_18900, Contract_Number, Group, hkstate, Avg_FinalScore
from Merge_final_HCC_Score
where Contract_Number not in ("", "N", "0") and Avg_FinalScore ne .;
quit;

/* Step 3: add the no-CR and no-HRA scores (unchanged) */
proc sql;
create table MA_Numerator_nCR_nHRA as
select distinct a.*, b.Avg_FinalScore as V28_NCR_HCC, a.Avg_FinalScore-b.Avg_FinalScore as DiffNCR,
case when a.Avg_FinalScore ^= b.Avg_FinalScore then 1 else 0 end as HadCR,
c.Avg_FinalScore as V28_NHRA_HCC, a.Avg_FinalScore-c.Avg_FinalScore as DiffNHRA,
case when a.Avg_FinalScore ^= c.Avg_FinalScore then 1 else 0 end as HadHRA
from MA_Numerator_w_Contract a left join Merge_final_hcc_score_ncr b on (a.bene_id_18900=b.bene_id_18900)
left join Merge_final_hcc_score_nhra c on (a.bene_id_18900=c.bene_id_18900) ;
quit;



******Also merge in number of people that are found to have CRs or HRAs directly from line level files;
libname crs 'P:\avma2\j10s\HCC\Medicare Advantage HCC calc\Data Build for HCC\People & Dx Datasets\With Only CRs';
libname hras 'P:\avma2\j10s\HCC\Medicare Advantage HCC calc\Data Build for HCC\People & Dx Datasets\With Only HRAs';

proc sql;
create table MA_Numerator_nCR_nHRA_ as 
select distinct a.*,
case when a.bene_id_18900=b.bene_id_18900 then 1 else 0 end as HadCR_InClaims,
case when a.bene_id_18900=c.bene_id_18900 then 1 else 0 end as HadHRA_InClaims
from MA_Numerator_nCR_nHRA a 
left join crs.inp_&yr. b on a.bene_id_18900=b.bene_id_18900
left join hras.inp_&yr. c on a.bene_id_18900=c.bene_id_18900;
quit;


***Add in the binaries for age sex and enrollment categories;
proc sql;
create table MA_Numerator_nCR_nHRA_1 as
select distinct a.*, b.*
from MA_Numerator_nCR_nHRA_ a left join MA_TotalPayments_Final_1 b on a.bene_id_18900=b.bene_id_18900;
quit;




**Also add in ACG Scores;
libname ACG 'P:\avma2\j10s\ACG\Output';
data ACG_&yr.;
set ACG.combined_acg_2016_2023;
if Year = &yr. then output;
run;


**Merge the acg scores in;
proc sql;
create table Add_ACG_Scores as
select distinct a.*, b.*
from MA_Numerator_nCR_nHRA_1 a left join ACG_&yr. b on a.bene_id_18900=b.bene_id_18900;
quit;

DATA Add_ACG_Scores_1;
set Add_ACG_Scores;
format DualCat $14.;
if Institution = 1 then DualCat = "Institution";
else if FullDual = 1 then DualCat = "Full Dual";
else if PartialDual = 1 then DualCat = "Partial Dual";
else if NonDual = 1 then DualCat = "Non Dual";
run;


ods select all;
ods output ParameterEstimates = V28_ACG_GLM_Coefs_&yr.;

proc glm data=Add_ACG_Scores_1;
  class DualCat hkstate;
  model Avg_FinalScore = unsc_totalcost_risk hkstate
        DualCat*F0_34 DualCat*F35_44 DualCat*F45_54 DualCat*F55_59 DualCat*F60_64
        DualCat*F65_69 DualCat*F70_74 DualCat*F75_79 DualCat*F80_84 DualCat*F85_89
        DualCat*F90_94 DualCat*F95_GT DualCat*M0_34 DualCat*M35_44 DualCat*M45_54
        DualCat*M55_59 DualCat*M60_64 DualCat*M65_69 DualCat*M70_74 DualCat*M75_79
        DualCat*M80_84 DualCat*M85_89 DualCat*M90_94 DualCat*M95_GT / solution;
  output out=Add_ACG_Scores_W_glm predicted=y_hcc residual=resid;
run;
quit;


proc export data=V28_ACG_GLM_Coefs_&yr.
    outfile="P:\avma2\j10s\Association between DECI & Upcoding\DECI-vs-ACG\Exhibit Outputs\Coefficients\V28_ACG_GLM_Coefs_&yr..xlsx"
    dbms=xlsx
    replace;
    sheet="Coefficients";
run;

**New code to group deci by the contract and enrollment group level;

/* Step 4: FFS average HCC score by group (new).
   Replaces the single all-FFS average (&TM_V28_Avg_Num_2023) as the comparison point. */
proc sql;
create table FFS_HCC_by_Group as
select Group, count(*) as Benes_FFS, mean(Avg_FinalScore) as FFS_HCC
from Merge_final_HCC_Score_TM
where Avg_FinalScore ne .
group by Group;
quit;

/* Step 5: MA average HCC score by contract AND group (was by contract only).
   The division by the FFS average moves to Step 6. */
proc sql;
create table contract_level_1 as
select Contract_Number, Group,
count(bene_id_18900) as Beneficiaries,
mean(Avg_FinalScore) as V28_HCC,
mean(V28_NCR_HCC) as V28_HCC_NCR,
mean(V28_NHRA_HCC) as V28_HCC_NHRA,
sum(HadCR) as HadCR,
sum(HadCR_InClaims) as HadCR_InClaims,
sum(HadHRA) as HadHRA,
sum(HadHRA_InClaims) as HadHRA_InClaims,
round(mean(unsc_totalcost_risk), 0.001) as Avg_ACG,
round(sum(y_hcc)/count(y_hcc),.001) as Avg_PredictedHCC,
round(sum(resid)/count(resid),.001) as Avg_Residuals
from Add_ACG_Scores_W_glm
group by Contract_Number, Group;
quit;


proc sql;
create table DECI_by_Contract_Group as
select a.Contract_Number, a.Group, a.Beneficiaries,
a.V28_HCC, a.V28_HCC_NCR, a.V28_HCC_NHRA,
b.FFS_HCC, c.MA_Demo, d.WeightedMean as FFS_Demo,
a.V28_HCC/b.FFS_HCC as HCC_Ratio, a.HadCR, a.HadCR_InClaims, a.HadHRA, a.HadHRA_InClaims,
c.MA_Demo/d.WeightedMean as Demo_Ratio, a.Avg_ACG, a.Avg_PredictedHCC, a.Avg_Residuals,
(a.V28_HCC/b.FFS_HCC)/(c.MA_Demo/d.WeightedMean) as DECI_Group,
(a.V28_HCC_NCR/b.FFS_HCC)/(c.MA_Demo/d.WeightedMean) as DECI_Group_NCR,
(a.V28_HCC_NHRA/b.FFS_HCC)/(c.MA_Demo/d.WeightedMean) as DECI_Group_NHRA
from contract_level_1 a
inner join FFS_HCC_by_Group b on a.Group=b.Group
inner join MA_Denom_by_Contract c on a.Contract_Number=c.ContractNumber and a.Group=c.Group
inner join National_FFS_Denominator d on a.Group=d.Group
order by a.Contract_Number, a.Group;
quit;


*Merge the numerator and the denominators;
proc sql;
create table Contract_level_Merged as
select Contract_Number,
sum(Beneficiaries) as Beneficiaries,
round(&&TM_V28_Avg_Num_&yr.., .001) as FFS_Numerator,
round(sum(V28_HCC*Beneficiaries)/sum(Beneficiaries), .001) as V28_HCC,
round(sum(V28_HCC_NCR*Beneficiaries)/sum(Beneficiaries), .001) as V28_HCC_NCR,
round(sum(V28_HCC_NHRA*Beneficiaries)/sum(Beneficiaries), .001) as V28_HCC_NHRA,
sum(HadCR) as HadCR,
sum(HadCR_InClaims) as HadCR_InClaims,
sum(HadHRA) as HadHRA,
sum(HadHRA_InClaims) as HadHRA_InClaims,
round(sum(Avg_ACG*Beneficiaries)/sum(Beneficiaries), .001) as Avg_ACG,
round(sum(Avg_PredictedHCC*Beneficiaries)/sum(Beneficiaries), .001) as Avg_PredictedHCC,
round(sum(Avg_Residuals*Beneficiaries)/sum(Beneficiaries), .001) as Avg_Residuals,
round(sum(Demo_Ratio*Beneficiaries)/sum(Beneficiaries), .001) as DECI_Denom,
round(sum(DECI_Group*Beneficiaries)/sum(Beneficiaries), .001) as DECI_V28,
round(sum(DECI_Group_NCR*Beneficiaries)/sum(Beneficiaries), .001) as DECI_V28_NCR,
round(sum(DECI_Group_NHRA*Beneficiaries)/sum(Beneficiaries), .001) as DECI_V28_NHRA
from DECI_by_Contract_Group
group by Contract_Number;
quit;




*Add in parent organizations;
proc import datafile = "P:\avma1\j10s\Rapid Disenrollment\Monthly_Report_By_Contract_&yr._12.csv"
out = ParentOrganizations_&yr.
dbms = csv
replace;
run;



proc sql;
create table Contract_level_Merged_2 as
select a.*, b.Parent_Organization, input(b.enrollment, best32.) as enrollment
from Contract_level_Merged a left join ParentOrganizations_&yr. b on a.Contract_Number=b.Contract_Number;
quit;





***Calculating Average ACG scores for TM and adding average for a year (one value) to the main dataset;
proc sql;
create table ACG_TM_Avg_&yr. as
select distinct a.bene_id_18900, b.unsc_totalcost_risk
from Merge_final_HCC_Score_TM a inner join ACG_&yr. b on a.bene_id_18900=b.bene_id_18900;
quit;



%global intercept V28_TM_ACG_Score_&yr.;
***Adding a TM macro for FFS numerator national average for the year;
proc means data= ACG_TM_Avg_&yr. noprint;
var unsc_totalcost_risk;
output out = mean_TM_ACG_Score mean = TM_ACG_Score;
run;

/* Step 2: Store the mean value in a macro variable using PROC SQL */
proc sql noprint;
    select TM_ACG_Score into :V28_TM_ACG_Score_&yr. trimmed
    from mean_TM_ACG_Score;
quit;


%PUT &&V28_TM_ACG_Score_&yr..;

data Contract_level_Merged_3;
set Contract_level_Merged_2;
TM_ACG = &&V28_TM_ACG_Score_&yr..;
run;




proc export data=work.Contract_level_Merged_3
    outfile="P:\avma2\j10s\Association between DECI & Upcoding\DECI-vs-ACG\Final Files\v28_Final_Contract_&yr..xlsx"
    dbms=xlsx replace;
run;
%mend;

%AllYears (yr = 2016);
%AllYears (yr = 2017);
%AllYears (yr = 2018);
%AllYears (yr = 2019);
%AllYears (yr = 2020);
%AllYears (yr = 2021);
%AllYears (yr = 2022);
%AllYears (yr = 2023);






***Combine all years;
%macro ImportYears(start=2016, end=2023);

    %do yr = &start %to &end;

        proc import datafile="P:\avma2\j10s\Association between DECI & Upcoding\DECI-vs-ACG\Final Files\v28_Final_Contract_&yr..xlsx"
            out=v28_Final_Contract_&yr.
            dbms=xlsx
            replace;
            guessingrows=max;
        run;

    %end;

%mend;
%ImportYears(start=2016, end=2023);



libname proj 'P:\avma2\j10s\Association between DECI & Upcoding\Final Files\';
data AllYears_ContractDECI;
set v28_Final_Contract_2016 (in = ina)
v28_Final_Contract_2017 (in = inb)
v28_Final_Contract_2018 (in = inc)
v28_Final_Contract_2019 (in = ind)
v28_Final_Contract_2020 (in = ine)
v28_Final_Contract_2021 (in = inf)
v28_Final_Contract_2022 (in = ing)
v28_Final_Contract_2023 (in = inh);
if ina then Year = 2016;
else if inb then Year = 2017;
else if inc then Year = 2018;
else if ind then Year = 2019;
else if ine then Year = 2020;
else if inf then Year = 2021;
else if ing then Year = 2022;
else if inh then Year = 2023;
run;



***Merge in contract characteristics from MA Focus data;
proc import datafile = 'P:\avma2\j10s\Association between DECI & Upcoding\MAFocus_Contract_V11.12.26.xlsx'
out = MA_Focus
dbms = xlsx;
sheet = "Data";
run;

proc sql;
create table Merge_Ma_Characteristics as
select distinct a.*, b.wt_pct_male, b.wt_pct_female, b.wt_pct_dual, b.wt_pct_race_ethncty_white, b.wt_pct_race_ethncty_black, b.wt_pct_race_ethncty_hispanic, 
b.wt_pct_race_ethncty_unk_othr, b.wt_pct_race_ethncty_asian, b.wt_pct_race_ethncty_natve_amin, b.pct_bene_dsnp, b.total_monthly_premium, b.overall_star_rating, b.part_C_star_rating,
b.num_zero_c_premium_plan, b.num_zero_cd_premium_plan
from AllYears_ContractDECI a left join MA_Focus b on a.Contract_Number=b.contract_id and a.Year=b.Year
order by a.Year, a.Contract_Number;
quit;

*Merge in number of contracts that are fully hmo;
proc import datafile = 'P:\avma2\j10s\Association between DECI & Upcoding\DECI-vs-ACG\contract_hmo_enrollment_2016_2023.csv'
out = HMO_Enrollment
dbms = csv;
run;

proc sql;
create table Add_HMO_Enrollment as
select distinct a.*, b.Percent_HMO
from Merge_Ma_Characteristics a left join HMO_Enrollment b on a.Contract_Number=b.Contract and a.Year=b.Year;
quit;


****Add in the contract level file from Medicode just for 2023;
proc import datafile = 'P:\avma1\j10s\HCCs MA vs TM\Medicode-2023-repo\Revised datasets\v28_Final_Contract.xlsx'
out = Medicode_2023
dbms = xlsx;
run;


proc sql;
create table MergeInPMPM as
select distinct a.*, b.WeightedPMPM, b.DECI_Adjusted_PMPM_Minus_5_9_
from Add_HMO_Enrollment a left join Medicode_2023 b on a.Contract_Number=b.Contract_Number and a.Year=b.Year
order by a.Year, a.Contract_Number;
quit;

proc export data=work.MergeInPMPM
    outfile="P:\avma2\j10s\Association between DECI & Upcoding\DECI-vs-ACG\Final Files\v28_Final_Contract_AllYears.xlsx"
    dbms=xlsx replace;
run;



