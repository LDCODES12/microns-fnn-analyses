# MICrONS × FNN — Complete Local Setup Guide

This single document contains **everything** you need to run the MICrONS × FNN analysis notebooks on your machine:

- Install the **FNN** Python package (`cajal/fnn`)
- Stand up the **MICrONS NDA v8** database locally (Docker **or** manual SQL ingest)
- Configure **DataJoint**
- Verify your setup with quick tests
- *(Optional)* Convert your `.py` scripts into `.ipynb` notebooks so they render nicely on GitHub
- Troubleshoot common issues

Save this file as **`SETUP.md`** at the root of your repo.

---

## Table of Contents

- [Prerequisites](#prerequisites)
- [Recommended repository layout](#recommended-repository-layout)
- [1) Create a Python environment](#1-create-a-python-environment)
- [2) Install the FNN package](#2-install-the-fnn-package)
- [3) Get the MICrONS NDA v8 database locally](#3-get-the-microns-nda-v8-database-locally)
  - [Option A — Docker image (pre-ingested DB)](#option-a--docker-image-pre-ingested-db)
  - [Option B — Manual SQL ingest (bring your own MySQL)](#option-b--manual-sql-ingest-bring-your-own-mysql)
  - [Making the Docker DB persistent & reachable from host (optional)](#making-the-docker-db-persistent--reachable-from-host-optional)
- [4) Configure DataJoint in notebooks](#4-configure-datajoint-in-notebooks)
- [5) Quick verification tests](#5-quick-verification-tests)
  - [A) Database tables respond](#a-database-tables-respond)
  - [B) FNN predicts on a dummy movie](#b-fnn-predicts-on-a-dummy-movie)
  - [C) End-to-end smoke test](#c-end-to-end-smoke-test)
- [6) Run the notebooks](#6-run-the-notebooks)
- [7) (Optional) Turn .py scripts into .ipynb notebooks](#7-optional-turn-py-scripts-into-ipynb-notebooks)
- [Troubleshooting & FAQ](#troubleshooting--faq)
- [Security & housekeeping](#security--housekeeping)
- [References](#references)

---

## Prerequisites

- **Disk space**
  - Docker image path: **~120–220 GB** free
  - Manual SQL ingest: **~115 GB** free (plus temporary headroom during import)
- **OS:** Linux, macOS, or Windows 10/11 (WSL2 highly recommended on Windows)
- **Python:** 3.8+
- **Docker + docker-compose:** required for the Docker database path
- **Optional GPU:** FNN runs on CPU just fine; NVIDIA GPU speeds it up
- **Optional AWS CLI:** for fast downloads (`aws s3 cp ... --no-sign-request`)

---

## Recommended repository layout

```text
microns-fnn-analyses/
├─ notebooks/                 # .ipynb notebooks you'll run and version
│  ├─ 01_fnn_microns_correlation_reliability.ipynb
│  ├─ 02_... (etc.)
├─ src/                       # optional: keep .py script versions here
├─ docs/                      # PDFs & references you want handy
│  ├─ s41586-025-08829-y.pdf
│  └─ two_photon_processed_data_and_metadata_technical_documentation_v8.pdf
├─ README.md                  # project overview + notebook index
├─ SETUP.md                   # this file (complete setup guide)
├─ .gitignore
└─ LICENSE
```

GitHub renders notebooks beautifully. Keep your "source-of-truth" notebooks in `notebooks/`, and commit them after running so the outputs are embedded.

---

## 1) Create a Python environment

```bash
# From your project root
python -m venv .venv

# macOS/Linux:
source .venv/bin/activate

# Windows (PowerShell):
# .\.venv\Scripts\Activate.ps1

pip install --upgrade pip
pip install numpy pandas matplotlib seaborn scipy tqdm scikit-learn joblib datajoint jupyter
```

---

## 2) Install the FNN package

Install straight from GitHub:

```bash
pip install git+https://github.com/cajal/fnn.git
```

Sanity check:

```python
# python -q  (or run in a notebook)
from fnn import microns
model, ids = microns.scan(session=8, scan_idx=5)  # loads the pretrained model & unit ids for scan 8-5
print(ids.head())                                  # should show a DataFrame with unit_id
```

---

## 3) Get the MICrONS NDA v8 database locally

Choose one of the paths below.

### Option A — Docker image (pre-ingested DB)

Clone the access repo (contains compose files & docs):

```bash
git clone https://github.com/cajal/microns-nda-access.git
cd microns-nda-access
```

Download the DB image tar (either method):

**AWS CLI (no credentials needed)**

```bash
aws s3 cp s3://bossdb-open-data/iarpa_microns/minnie/functional_data/two_photon_processed_data_and_metadata/database_v8/functional_data_database_container_image_v8.tar . --no-sign-request
```

**Direct download:** link is in that repo's README (download starts immediately).

Load the image & start the DB:

```bash
docker load --input functional_data_database_container_image_v8.tar
docker-compose up -d database
```

Defaults you'll use in notebooks:

- **Host (inside Docker network):** `database`
- **Username:** `root`
- **Password:** `microns123`
- **Port:** `3306`

**Notes**

- On macOS, allocate 8–12 GB RAM to Docker to avoid MySQL disconnects.
- First queries can be slow; they cache and speed up after.
- The provided compose DB is not persistent unless you add volumes (see below).

### Option B — Manual SQL ingest (bring your own MySQL)

Prepare a MySQL server reachable from your machine (local or remote).

Download the SQL dump (~115 GB):

```bash
aws s3 cp s3://bossdb-open-data/iarpa_microns/minnie/functional_data/two_photon_processed_data_and_metadata/database_v8/functional_data_database_sql_dump_v8.sql . --no-sign-request
```

Create schema and import (takes hours):

```bash
# In MySQL:
# CREATE DATABASE microns_phase3_nda;

# Import (increase packet size; '--compress' helps on remote hosts)
mysql --compress --max_allowed_packet=2147483648 \
  -h <YOUR_DB_HOST> -u <YOUR_USER> -p microns_phase3_nda \
  < functional_data_database_sql_dump_v8.sql
```

Use your host/user/password in the notebooks' DataJoint config.

### Making the Docker DB persistent & reachable from host (optional)

If you used Option A and want your DB to persist and be reachable from your host (e.g., Jupyter outside Docker), create `docker-compose.override.yml` in `microns-nda-access/`:

```yaml
version: '3.8'
services:
  database:
    ports:
      - "3306:3306"      # expose MySQL to host
    volumes:
      - dbdata:/var/lib/mysql  # persist data on a named volume
volumes:
  dbdata:
```

Then apply:

```bash
docker-compose up -d database
```

Now in notebooks on your host, set:

```python
dj.config['database.host'] = '127.0.0.1'
```

---

## 4) Configure DataJoint in notebooks

Paste this at the top of each notebook:

```python
import datajoint as dj

# Schema name matches the DB schema
nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')

# If the notebook runs INSIDE the Docker network (from microns-nda-access):
dj.config['database.host'] = 'database'

# If your notebook runs on the host (VS Code / local Jupyter):
# dj.config['database.host'] = '127.0.0.1'  # or the LAN IP of your DB machine

dj.config['database.user'] = 'root'
dj.config['database.password'] = 'microns123'
```

**Heads-up:** In different parts of the schema you'll see the session key as either `scan_session` or `session`.
If a query returns 0 rows, try switching that field name in your `scan_key`.

---

## 5) Quick verification tests

### A) Database tables respond

```python
import datajoint as dj
nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')

dj.config['database.host'] = 'database'  # or '127.0.0.1'
dj.config['database.user'] = 'root'
dj.config['database.password'] = 'microns123'

# Try 'scan_session' first; if empty, try 'session'
scan_key = {'scan_session': 8, 'scan_idx': 5}
n_trials = len((nda.Trial & scan_key).fetch())
n_units  = len((nda.ScanUnit & scan_key).fetch())
print("Trials:", n_trials, " Units:", n_units)  # should be non-zero
```

### B) FNN predicts on a dummy movie

```python
import numpy as np
from fnn import microns

model, ids = microns.scan(session=8, scan_idx=5)
frames = np.zeros((30, 144, 256), dtype="uint8")  # 1 second @ 30 fps
resp = model.predict(stimuli=frames)              # shape: (T, n_units)
print(resp.shape)                                  # e.g., (30, <num_units>)
```

### C) End-to-end smoke test

```python
import numpy as np, pandas as pd
import datajoint as dj
from fnn import microns

dj.config['database.host'] = 'database'  # or '127.0.0.1'
dj.config['database.user'] = 'root'
dj.config['database.password'] = 'microns123'
nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')

scan_key = {'scan_session': 8, 'scan_idx': 5}
# fetch a trial window
start, end = (nda.Trial & scan_key).fetch1('start_idx', 'end_idx')
movie = (nda.Stimulus & scan_key).fetch1('movie')[:, :, start:end]
movie = np.transpose(movie, (2, 0, 1))

model, ids = microns.scan(session=8, scan_idx=5)
pred = model.predict(stimuli=movie)
print("Pred shape:", pred.shape)  # (T, n_units)
```

---

## 6) Run the notebooks

From your project root:

```bash
jupyter lab
```

- Open any notebook in `notebooks/` and Run All.
- Save after running so plots are embedded (GitHub will render them beautifully).

Common parameters inside notebooks:

- **Scan:** `session`, `scan_idx` (often 8, 5)
- **Sampling:** `num_trials_to_analyze`, `num_neurons_to_analyze`
- **Baseline features:** PCA components (e.g., 50–100)

---

## 7) (Optional) Turn .py scripts into .ipynb notebooks

### Method A — VS Code (no extra packages)

1. Install the Python and Jupyter extensions in VS Code.

2. In your `.py` file, add cell markers and a top markdown cell:

```python
# %% [markdown]
# # FNN × MICrONS — Correlation & Reliability (Scan 8–5)
# One-paragraph overview...

# %%
# (paste your entire analysis script here)
```

3. Press `Ctrl+Shift+P` → `Jupyter: Export Current Python File as Jupyter Notebook`.

4. Save as e.g. `notebooks/01_fnn_microns_correlation_reliability.ipynb`.

5. Open the notebook, Run All, then Save (embeds outputs for GitHub).

### Method B — Jupytext (keeps .py and .ipynb in sync)

```bash
pip install jupytext nbformat
jupytext --to ipynb src/01_fnn_microns_correlation_reliability.py -o notebooks/01_fnn_microns_correlation_reliability.ipynb
```

**(Optional pairing via config file)** Create `.jupytext.toml` at repo root:

```toml
formats = "ipynb,notebooks//py:percent"
notebook_metadata_filter = "-all"
cell_metadata_filter = "-all"
```

Now edits sync both ways.

---

## Troubleshooting & FAQ

### "Lost connection to MySQL server" (often macOS Docker)
Allocate 8–12 GB RAM to Docker → restart DB container → rerun cells.

### Outside the Docker network — what host do I use?
Use `127.0.0.1` (or your DB machine's LAN IP) in `dj.config['database.host']`. Ensure port 3306 is open.

### No repeated stimulus found
Some notebooks require ≥2 repeats. Try a different scan or relax the repeat threshold in the notebook.

### Prediction/trace length mismatch
Notebooks slice by `start_idx:end_idx`. If lengths don't match, those trials are skipped. Verify frame counts.

### First query is slow
Expected. Later queries are faster due to caching.

### Schema key confusion (scan_session vs session)
If a query returns 0 rows, try switching the field name in your `scan_key`.

### mysqlclient / MySQL client build errors
Install system headers (`libmysqlclient-dev` / `mysql-client` on Debian/Ubuntu, Xcode CLT on macOS), or use `pymysql` via DataJoint if needed.

### GPU support
FNN can use NVIDIA GPUs for speed, but CPU is fine for small/medium runs.

### Persisting DB data in Docker
Add a named volume in `docker-compose.override.yml` (see section above).

### Port already in use (3306)
Stop your local MySQL or change the host port mapping (e.g., `"3307:3306"`).

---

## Security & housekeeping

- The sample credentials are from the public MICrONS guide (`root` / `microns123`).
- For shared servers, change credentials and do not commit secrets.

Add a `.gitignore` that excludes virtual envs, notebook checkpoints, and generated outputs:

```gitignore
# Python
__pycache__/
*.pyc
.venv/
venv/
env/

# Jupyter
.ipynb_checkpoints/
*.egg-info/

# VS Code
.vscode/

# Outputs
out/
*.png
*.pdf
```

---

## References

### FNN (Foundation neural network) — GitHub: https://github.com/cajal/fnn (MIT)

Install:

```bash
pip install git+https://github.com/cajal/fnn.git
```

**Paper (Nature, 2025):** Foundation model of neural activity predicts response to new stimulus types and anatomy.

### MICRONS NDA v8 — GitHub: https://github.com/cajal/microns-nda-access (GPL-3.0)

Provides Docker image / SQL dump and Jupyter scaffolding for the MICRONS database.

See `docs/` in this repo for:

- FNN paper PDF (`s41586-025-08829-y.pdf`)
- MICrONS v8 Technical Documentation (`two_photon_processed_data_and_metadata_technical_documentation_v8.pdf`)

---

**You're set.** If anything here doesn't behave on your machine, open an issue with your OS, Python version, Docker version, and the exact error message so we can debug quickly.