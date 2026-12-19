# Data provenance

Source: [CMS Payroll-Based Journal Daily Nurse Staffing](https://data.cms.gov/quality-of-care/payroll-based-journal-daily-nurse-staffing). The six quarterly extracts cover January 1, 2025 through June 30, 2026. They contain only publicly reported Illinois facility-level daily observations.

| Field | Meaning |
|---|---|
| PROVNUM | CMS facility identifier, treated as a string |
| STATE | State code (IL) |
| WorkDate | Date of the staffing observation (YYYYMMDD) |
| MDScensus | Daily resident census based on MDS data |
| Hrs_RN | Reported paid hours for the RN job category, including employee and contract hours |

The compressed extracts are sufficient to reproduce the main analysis offline. [sources.csv](sources.csv) records the original national file URLs, SHA-256 digests, Illinois row counts and facility counts. [extract_sha256.csv](extract_sha256.csv) records the exact compressed files shipped here.

To reconstruct the extracts from national data, download the six CSVs listed in sources.csv to a separate directory, then run from the repository root:

```bash
python source/prepare_data.py /path/to/national-csvs
```

The script verifies every national file digest, filters the five columns to Illinois and checks row and facility totals. CMS may revise published historical files, so a digest mismatch indicates that the downloaded file differs from the study snapshot. Compressed bytes may differ when rebuilding, even when extracted rows are identical. The national files total about 1.4 GB uncompressed.

See the [CMS data dictionary](https://data.cms.gov/resources/payroll-based-journal-daily-nurse-staffing-data-dictionary) and [methodology](https://data.cms.gov/resources/payroll-based-journal-methodology) for reporting and data limitations.
