# get.sh NAME URL COMMIT: gets one commit of a repository into /NAME.
set -e; git init -q /$1; cd /$1; git remote add origin $2; git fetch -q --depth 1 origin $3; git checkout -q FETCH_HEAD
