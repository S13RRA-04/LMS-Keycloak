param(
  [string]$EnvFile = ".env.bootstrap-admin",
  [string]$KeycloakBaseUrl = "https://keycloak.cetu.online",
  [string]$Realm = "cetu",
  [string]$AdminRealm = "master",
  [string]$AdminClientId = "admin-cli",
  [int]$LoginActionSeconds = 900,
  [int]$UserActionSeconds = 900,
  [int]$AdminActionSeconds = 43200,
  [int]$LoginSeconds = 1800
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeDir = Resolve-Path (Join-Path $scriptDir "..")
$envPath = if ([System.IO.Path]::IsPathRooted($EnvFile)) {
  $EnvFile
} else {
  Join-Path $runtimeDir $EnvFile
}

function Import-DotEnv([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) {
    throw "Missing Keycloak admin env file: $Path"
  }

  $values = @{}
  foreach ($line in Get-Content -LiteralPath $Path) {
    $trimmed = $line.Trim()
    if (-not $trimmed -or $trimmed.StartsWith("#")) {
      continue
    }

    $parts = $trimmed -split "=", 2
    if ($parts.Count -ne 2) {
      continue
    }

    $value = $parts[1].Trim()
    if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
      $value = $value.Substring(1, $value.Length - 2)
    }
    $values[$parts[0].Trim()] = $value
  }
  return $values
}

function Require-Env([hashtable]$Values, [string]$Name) {
  if (-not $Values.ContainsKey($Name) -or [string]::IsNullOrWhiteSpace($Values[$Name])) {
    throw "$Name is required in $envPath"
  }
  return $Values[$Name]
}

$envValues = Import-DotEnv -Path $envPath
$adminUsername = Require-Env -Values $envValues -Name "KEYCLOAK_ADMIN_USERNAME"
$adminPassword = Require-Env -Values $envValues -Name "KEYCLOAK_ADMIN_PASSWORD"
$baseUrl = $KeycloakBaseUrl.TrimEnd("/")

$tokenBody = @{
  grant_type = "password"
  client_id = $AdminClientId
  username = $adminUsername
  password = $adminPassword
}

Write-Host "Authenticating to Keycloak admin API at $baseUrl for realm $Realm."
$tokenResponse = Invoke-RestMethod `
  -Method Post `
  -Uri "$baseUrl/realms/$AdminRealm/protocol/openid-connect/token" `
  -ContentType "application/x-www-form-urlencoded" `
  -Body $tokenBody

$headers = @{
  Authorization = "Bearer $($tokenResponse.access_token)"
}

$realmUrl = "$baseUrl/admin/realms/$Realm"
$currentRealm = Invoke-RestMethod -Method Get -Uri $realmUrl -Headers $headers

$currentRealm.accessCodeLifespanUserAction = $LoginActionSeconds
$currentRealm.actionTokenGeneratedByUserLifespan = $UserActionSeconds
$currentRealm.actionTokenGeneratedByAdminLifespan = $AdminActionSeconds
$currentRealm.accessCodeLifespanLogin = $LoginSeconds

$body = $currentRealm | ConvertTo-Json -Depth 100
Invoke-RestMethod `
  -Method Put `
  -Uri $realmUrl `
  -Headers ($headers + @{ "Content-Type" = "application/json" }) `
  -Body $body

$updatedRealm = Invoke-RestMethod -Method Get -Uri $realmUrl -Headers $headers

Write-Host "Updated Keycloak login/action lifespans:"
Write-Host "  accessCodeLifespanUserAction=$($updatedRealm.accessCodeLifespanUserAction) seconds"
Write-Host "  actionTokenGeneratedByUserLifespan=$($updatedRealm.actionTokenGeneratedByUserLifespan) seconds"
Write-Host "  actionTokenGeneratedByAdminLifespan=$($updatedRealm.actionTokenGeneratedByAdminLifespan) seconds"
Write-Host "  accessCodeLifespanLogin=$($updatedRealm.accessCodeLifespanLogin) seconds"
