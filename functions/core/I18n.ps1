# Language files: config/lang/<code>.json, flat "key": "text".
# Each file also carries lang.name, lang.rtl ("true"/"false") and lang.font, so adding a language needs no code.

$script:ZLang = 'en'
$script:ZStrings = @{}
$script:ZStringsEn = @{}

function Get-ZAvailableLanguage {
    @(Get-ZResourceList 'config/lang/' | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
}

function Get-ZDefaultLanguage {
    param(
        [string[]]$Available = (Get-ZAvailableLanguage),
        [string]$Culture = (Get-UICulture).Name
    )
    $full = $Culture.ToLower()
    $short = ($full -split '-')[0]
    if ($Available -contains $full) { return $full }
    if ($Available -contains $short) { return $short }
    'en'
}

function Import-ZLanguage {
    param([Parameter(Mandatory)][string]$Lang)
    $script:ZStringsEn = ConvertFrom-ZJsonHash (Get-ZResource 'config/lang/en.json')
    try { $script:ZStrings = ConvertFrom-ZJsonHash (Get-ZResource "config/lang/$Lang.json") }
    catch {
        Write-ZLog "Language '$Lang' unavailable, falling back to English: $_" -Level WARN
        $Lang = 'en'
        $script:ZStrings = $script:ZStringsEn
    }
    $script:ZLang = $Lang
}

function Get-ZString {
    # Current language, then English, then the key itself: never an empty label.
    param([Parameter(Mandatory)][string]$Key)
    foreach ($table in $script:ZStrings, $script:ZStringsEn) {
        if ($table -and $table[$Key]) { return $table[$Key] }
    }
    $Key
}

function Test-ZRtl { (Get-ZString 'lang.rtl') -eq 'true' }
