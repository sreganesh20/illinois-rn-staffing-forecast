"""Build the Illinois extracts from CMS national CSV files in a separate directory.
Usage: python source/prepare_data.py PATH_TO_NATIONAL_CSV_DIRECTORY
The folder must contain the six original files named in data/sources.csv.
"""
import argparse, hashlib
from pathlib import Path
import pandas as pd
ROOT=Path(__file__).resolve().parents[1]
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("national_csv_directory",type=Path)
    args=parser.parse_args()
    for row in pd.read_csv(ROOT/'data/sources.csv').itertuples():
        path=args.national_csv_directory/row.source_url.split('/')[-1]
        with path.open('rb') as source:
            assert hashlib.file_digest(source,'sha256').hexdigest()==row.national_sha256
        cols=['PROVNUM','STATE','WorkDate','MDScensus','Hrs_RN']
        chunks=pd.read_csv(path,encoding='latin1',usecols=cols,dtype={'PROVNUM':str},chunksize=100000)
        frame=pd.concat([c.loc[c.STATE.eq('IL'),cols] for c in chunks],ignore_index=True)
        assert len(frame)==row.illinois_days and frame.PROVNUM.nunique()==row.illinois_homes
        frame.to_csv(ROOT/'data'/f'{row.quarter}.csv.gz',index=False)
if __name__=='__main__':main()
