#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

if [[ ${#@} -lt 4 ]]; then
    echo "Usage: $0 semver chart values package"
    echo "* semver: semver-formatted version for this package"
    echo "* chart: the directory to output the chart"
    echo "* values: the values file"
    echo "* package: the directory to output the packaged chart"
    exit 1
fi

version=$1
chartdir=$2
values=$3
pkgdir=$4

OLM_RELEASE_IMG_REF=$(go run util/image-canonical-ref/main.go ${IMAGE_REPO}:${version})
OPM_IMAGE_REF=$(go run util/image-canonical-ref/main.go ${OPERATOR_REGISTRY_IMAGE})

echo "Using OPM image ${OPM_IMAGE_REF}"
echo "Using OLM image ${OLM_RELEASE_IMG_REF}"

go tool yq -i '.olm.image.ref = "'"${OLM_RELEASE_IMG_REF}"'"' $values
go tool yq -i '.catalog.image.ref = "'"${OLM_RELEASE_IMG_REF}"'"' $values
go tool yq -i '.package.image.ref = "'"${OLM_RELEASE_IMG_REF}"'"' $values
go tool yq -i '.catalog.opmImageArgs = "--opmImage='"${OPM_IMAGE_REF}"'"' $values

charttmpdir=$(mktemp -d 2>/dev/null || mktemp -d -t charttmpdir)

charttmpdir=${charttmpdir}/chart

cp -R deploy/chart/ "${charttmpdir}"

# overwrite the destination Chart.yaml file with a modified copy containing the version
sed "s/^[Vv]ersion:.*\$/version: ${version}/" deploy/chart/Chart.yaml > "${charttmpdir}/Chart.yaml"

mkdir -p "${chartdir}"

go tool helm template -n olm -f "${values}" --include-crds --output-dir "${charttmpdir}" "${charttmpdir}"

cp -R "${charttmpdir}"/olm/{templates,crds}/. "${chartdir}"

# clear previous templates
rm -rf "${charttmpdir}"/olm

# copy over values with resolved image refs
cp $values "${charttmpdir}/values.yaml"

# package up the chart with resolved values
go tool helm package "${charttmpdir}" --destination "${pkgdir}"
