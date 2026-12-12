#!/usr/bin/env bash
# One-command clean rebuild, screenshot upload, TestFlight beta & App Store v1.0.0 re-submission.
# Keeps login.keychain-db unlocked for 2h so subsequent SSH builds work without re-prompting.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo ">>> 1/5 Unlocking macOS login keychain for non-interactive SSH codesign..."
if [[ -f "fastlane/.env" ]]; then
  set -a
  source "fastlane/.env"
  set +a
fi
KC="${HOME}/Library/Keychains/${KEYCHAIN_PATH:-login.keychain-db}"
if [[ -n "${KEYCHAIN_PASSWORD:-}" ]]; then
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KC"
  security set-keychain-settings -t 7200 "$KC" || true
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KC" >/dev/null 2>&1 || true
else
  security unlock-keychain "$KC"
  security set-keychain-settings -t 7200 "$KC" || true
fi

echo ">>> 2/5 Building, signing, auditing (0 UIWebView) & uploading new build to TestFlight..."
fastlane ios beta

echo ">>> 3/5 Uploading clean screenshots & metadata to App Store Connect..."
fastlane ios release skip_binary:true

echo ">>> 4/5 Waiting for new build to finish processing, attaching to v1.0.0 & submitting for review..."
ruby - <<'RB'
require 'json'
require 'net/http'
require 'openssl'
require 'base64'
require 'time'

env = Hash[File.readlines("fastlane/.env").filter_map { |l| k,v = l.strip.split("=",2); [k, v.gsub(/\A"|"\z/,"")] if k && v && !l.strip.start_with?("#") }]
b64 = ->(d){ Base64.urlsafe_encode64(d, padding: false) }
make_jwt = -> {
  h = b64.call({alg:"ES256",kid:env["ASC_KEY_ID"],typ:"JWT"}.to_json)
  n = Time.now.to_i
  p = b64.call({iss:env["ASC_ISSUER_ID"],iat:n,exp:n+600,aud:"appstoreconnect-v1"}.to_json)
  ec = OpenSSL::PKey.read(File.read(File.expand_path(env["ASC_KEY_FILEPATH"], "fastlane")))
  a = OpenSSL::ASN1.decode(ec.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest("#{h}.#{p}")))
  "#{h}.#{p}.#{b64.call(a.value[0].value.to_s(2).rjust(32,"\x00")[-32,32] + a.value[1].value.to_s(2).rjust(32,"\x00")[-32,32])}"
}

def asc(method, path, jwt, body = nil)
  uri = URI("https://api.appstoreconnect.apple.com#{path}")
  klass = { "GET" => Net::HTTP::Get, "POST" => Net::HTTP::Post, "PATCH" => Net::HTTP::Patch }[method]
  req = klass.new(uri)
  req["Authorization"] = "Bearer #{jwt}"
  req["Content-Type"] = "application/json" if body
  req.body = body.to_json if body
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  raw = res.body.to_s
  [res.code.to_i, raw.empty? ? {} : (JSON.parse(raw) rescue { "raw" => raw })]
end

app_id = "6846553755"
ver_id = "a361d537-8b58-48a7-a19f-ab155e78377f"
ext_id = "cd1e182d-e6e6-4ce0-9e5e-0a2e54ef9ac8"
old_build_id = "a4936e93-e299-47fe-990e-f130db734193"

new_build = nil
30.times do |i|
  jwt = make_jwt.call
  _, resp = asc("GET", "/v1/builds?filter[app]=#{app_id}&sort=-uploadedDate&limit=5", jwt)
  cand = (resp["data"] || []).find { |b| b["id"] != old_build_id }
  if cand
    state = cand.dig("attributes", "processingState")
    ver = cand.dig("attributes", "version")
    puts "   [poll #{i+1}] build #{ver} (#{cand['id']}) state=#{state}"
    if state == "VALID"
      new_build = cand
      break
    end
  else
    puts "   [poll #{i+1}] waiting for uploaded build to appear on ASC..."
  end
  sleep 15
end

abort("Timed out waiting for new build to become VALID") unless new_build

jwt = make_jwt.call
bid = new_build["id"]
bver = new_build.dig("attributes", "version")

# Attach to App Store v1.0.0
c1, _ = asc("PATCH", "/v1/appStoreVersions/#{ver_id}/relationships/build", jwt, { data: { type: "builds", id: bid } })
puts "Attach build #{bver} to v1.0.0 -> HTTP #{c1}"

# Attach to TestFlight External Group + Beta App Review
c2, _ = asc("POST", "/v1/betaGroups/#{ext_id}/relationships/builds", jwt, { data: [{ type: "builds", id: bid }] })
puts "Attach build #{bver} to OpenSurf EU Beta -> HTTP #{c2}"
c3, _ = asc("POST", "/v1/betaAppReviewSubmissions", jwt, { data: { type: "betaAppReviewSubmissions", relationships: { build: { data: { type: "builds", id: bid } } } } })
puts "Submit build #{bver} to TestFlight Beta Review -> HTTP #{c3}"

# Create fresh App Store Review Submission + add v1.0.0 + submit
c4, r4 = asc("POST", "/v1/reviewSubmissions", jwt, {
  data: { type: "reviewSubmissions", attributes: { platform: "IOS" }, relationships: { app: { data: { type: "apps", id: app_id } } } }
})
sub_id = r4.dig("data", "id")
puts "Create reviewSubmission -> HTTP #{c4} (#{sub_id})"

c5, r5 = asc("POST", "/v1/reviewSubmissionItems", jwt, {
  data: { type: "reviewSubmissionItems", relationships: { reviewSubmission: { data: { type: "reviewSubmissions", id: sub_id } }, appStoreVersion: { data: { type: "appStoreVersions", id: ver_id } } } }
})
puts "Add v1.0.0 to submission -> HTTP #{c5} #{c5 >= 400 ? r5 : 'OK'}"

c6, r6 = asc("PATCH", "/v1/reviewSubmissions/#{sub_id}", jwt, {
  data: { type: "reviewSubmissions", id: sub_id, attributes: { submitted: true } }
})
puts "Submit v1.0.0 to App Review -> HTTP #{c6} #{c6 >= 400 ? r6 : 'SUBMITTED!'}"

_, vcheck = asc("GET", "/v1/appStoreVersions/#{ver_id}", jwt)
final_state = vcheck.dig("data", "attributes", "appStoreState")
puts "Verified App Store v1.0.0 state: #{final_state}"

File.write(
  "evidence-private/02-appstore-v1/appstore_v1_resubmission_#{bver}.json",
  JSON.pretty_generate({ timestamp_utc: Time.now.utc.iso8601, build_id: bid, build_version: bver, submission_id: sub_id, app_store_state: final_state })
)
RB

echo ">>> 5/5 Sealing SHA-256 evidence manifest..."
./scripts/hash_evidence.sh
echo "ALL DONE! Clean OpenSurf build is live on TestFlight and submitted to App Store Review!"
