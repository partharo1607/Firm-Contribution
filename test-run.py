import os

repo_path = os.getenv("CANDIDATE_REPO_PATH")

print("Path exists:", os.path.exists(repo_path))
print("Is directory:", os.path.isdir(repo_path))