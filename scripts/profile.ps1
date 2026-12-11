function Open-Current-Directory {
    explorer .
}


function rcode($remote_name, $remote_path) {
    code --folder-uri=vscode-remote://ssh-remote+$remote_name/$remote_path
}

function Replace-NewLine-In-PDF {
	$s = $(Get-Clipboard) | ? {$_ -notlike "file:*"} | ? {$_ -notlike "条款*"}
	$s = $s -join ""
	echo $s
	Set-Clipboard $s
}

New-Alias rnip Replace-NewLine-In-PDF

function proxy7890 {
	$Env:http_proxy="http://127.0.0.1:7890";$Env:https_proxy="http://127.0.0.1:7890"
}
function unset_proxy7890 {
	$env:http_proxy="";$env:https_proxy="";
}

New-Alias proxy proxy7890
New-Alias unproxy unset_proxy7890


Set-Alias e. Open-Current-Directory
New-Alias which Get-Command
New-Alias exp explorer.exe
New-Alias vim nvim

function git-status { git status }
New-Alias gst git-status

function git-diff { git diff }
New-Alias gd git-diff

function git-log { git log --decorate --graph}
New-Alias glog git-log

function git-log-stat { git log --stat }
New-Alias glgs git-log-stat

function hexo-clean-generate-deploy { hexo clean; hexo g; hexo d }
New-Alias hexo-cgd hexo-clean-generate-deploy

function hexo-clean-generate-server { hexo clean; hexo g; hexo s }
New-Alias hexo-cgs hexo-clean-generate-server

# function git-commit-m { git commit -m $args }
# New-Alias gcm git-commit-m

# ---- synced from scripts/.myfunc ----

# `source $HOME/.ai.api_base_key` only imports its "export NAME=value" lines,
# the shell functions stored in that file are replaced by the ones below.
$KeyFile = Join-Path $HOME '.ai.api_base_key'
if (Test-Path $KeyFile) {
    foreach ($Line in Get-Content $KeyFile) {
        if ($Line -match '^\s*export\s+([A-Za-z_]\w*)=(.*)$') {
            Set-Item "Env:$($Matches[1])" $Matches[2].Trim().Trim('"').Trim("'")
        }
    }
}

# sort df
function sdf {
    Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used } | Sort-Object Used -Descending |
        Format-Table Name, @{n = 'Used (GB)'; e = { [math]::Round($_.Used / 1GB, 1) }}, @{n = 'Free (GB)'; e = { [math]::Round($_.Free / 1GB, 1) }}
}

function unset_proxy {
    Remove-Item Env:http_proxy, Env:https_proxy, Env:HTTP_PROXY, Env:HTTPS_PROXY, Env:all_proxy -ErrorAction SilentlyContinue
}

function Get-FileDate { Get-Date -Format 'yyyyMMdd_HHmmss' }
New-Alias fdate Get-FileDate

function pdfcat($Path) {
    if (-not $Path) {
        echo 'Usage: pdfcat <path-to-pdf>'
        echo 'Example: pdfcat .\Downloads\2605.11005v1.pdf'
        return
    }

    pdftotext -layout $Path -
}

function echo_eval($Command) {
    echo ">>> $Command"
    Invoke-Expression $Command
}

# Markdown pager for the ai_* functions: sd (streamdown) when installed
$RenderCommand = Get-Command sd -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source

# Streams text to the pager as UTF-8, or prints it when the pager is missing.
# PowerShell 5.1 re-encodes text piped to or between native commands and corrupts non-ASCII output.
function Out-Render {
    param([Parameter(ValueFromPipeline = $true)][string]$Text)

    begin {
        if ($RenderCommand) {
            $StartInfo = New-Object System.Diagnostics.ProcessStartInfo
            $StartInfo.FileName = $RenderCommand
            $StartInfo.UseShellExecute = $false
            $StartInfo.RedirectStandardInput = $true
            $StartInfo.StandardInputEncoding = [Text.Encoding]::UTF8
            $RenderProcess = [Diagnostics.Process]::Start($StartInfo)
        }
    }

    process {
        if ($RenderProcess) {
            $RenderProcess.StandardInput.Write($Text)
            $RenderProcess.StandardInput.Flush()
        } else {
            Write-Host -NoNewline $Text
        }
    }

    end {
        if ($RenderProcess) {
            $RenderProcess.StandardInput.Close()
            $RenderProcess.WaitForExit()
        }
    }
}

# Runs a pipeline of native tools through cmd.exe, so that they exchange raw bytes
# instead of the text re-encoded by PowerShell 5.1
function Invoke-NativePipe($CommandLine) {
    cmd /c $CommandLine
}

function zhihu_answer_render($Id) {
    # No quotes inside the command line, cmd.exe would not pass escaped quotes through
    $Pipe = "zhihu answer $Id --json | jq -r .content | pandoc -f html -t gfm-raw_html --wrap=none"
    if ($RenderCommand) { $Pipe += " | $RenderCommand" }
    Invoke-NativePipe $Pipe
}
New-Alias zar zhihu_answer_render

function zhihu-answer { zhihu answer @args }
function zhihu-feed { zhihu feed @args }
function zhihu-hot { zhihu hot -l @args }
function html2md { pandoc -f html -t gfm-raw_html --wrap=none @args }

New-Alias za zhihu-answer
New-Alias zf zhihu-feed
New-Alias zhl zhihu-hot

function New-AiRequestBody($SystemPrompt, $InputText, $Model, $MaxTokens, $Temperature, [switch]$Stream) {
    $Body = [ordered]@{
        model       = $Model
        messages    = @(
            @{ role = 'system'; content = $SystemPrompt },
            @{ role = 'user'; content = $InputText }
        )
        max_tokens  = $MaxTokens
        temperature = $Temperature
    }
    if ($Stream) { $Body['stream'] = $true }

    $Body | ConvertTo-Json -Depth 5
}

function Invoke-AiChat($SystemPrompt, $InputText, $Model, $MaxTokens, $Temperature) {
    $Response = Invoke-RestMethod -Method Post -Uri $env:OPENAI_API_BASE -ContentType 'application/json; charset=utf-8' `
        -Headers @{ Authorization = "Bearer $env:OPENAI_API_KEY" } `
        -Body (New-AiRequestBody $SystemPrompt $InputText $Model $MaxTokens $Temperature)

    if ($Response.error) { $Response.error.message } else { $Response.choices[0].message.content }
}

function ai_translate_text($InputText, $Model = 'deepseek-v4-flash', $MaxTokens = 16384, $Temperature = 1.0) {
    Invoke-AiChat 'You are a translation expert. You will translate the following messages into Chinese and do not add any other explanations.' `
        $InputText $Model $MaxTokens $Temperature | Out-Render
}

function ai_ask($InputText, $Model = 'deepseek-v4-flash', $MaxTokens = 16384, $Temperature = 1.0) {
    Invoke-AiChat 'You are a helpful assistant.' $InputText $Model $MaxTokens $Temperature | Out-Render
}

function ai_ask_stream($InputText, $Model = 'deepseek-v4-flash', $MaxTokens = 16384, $Temperature = 1.0) {
    $Bytes = [Text.Encoding]::UTF8.GetBytes((New-AiRequestBody 'You are a helpful assistant.' $InputText $Model $MaxTokens $Temperature -Stream))

    $Request = [System.Net.HttpWebRequest]::Create($env:OPENAI_API_BASE)
    $Request.Method = 'POST'
    $Request.ContentType = 'application/json'
    $Request.Headers.Add('Authorization', "Bearer $env:OPENAI_API_KEY")
    $Request.ContentLength = $Bytes.Length
    $RequestStream = $Request.GetRequestStream()
    $RequestStream.Write($Bytes, 0, $Bytes.Length)
    $RequestStream.Close()

    # The answer arrives as "data: {...}" lines, read them one by one so that it shows up while streaming
    $Response = $Request.GetResponse()
    $Reader = New-Object System.IO.StreamReader($Response.GetResponseStream(), [Text.Encoding]::UTF8)
    try {
        while ($null -ne ($Line = $Reader.ReadLine())) {
            if ($Line -notmatch '^data:\s*(.+)$') { continue }
            $Data = $Matches[1]
            if ($Data -eq '[DONE]') { continue }

            $Chunk = $Data | ConvertFrom-Json
            foreach ($Text in $Chunk.choices[0].message.content, $Chunk.choices[0].delta.content, $Chunk.error.message, $Chunk.message) {
                if ($Text) {
                    $Text | Out-Render
                    break
                }
            }
        }
    } finally {
        $Reader.Close()
        $Response.Close()
    }
}

New-Alias tt ai_translate_text
New-Alias ask ai_ask
New-Alias sask ai_ask_stream

function moonshot_balance {
    # curl.exe: in Windows PowerShell "curl" is an alias of Invoke-WebRequest
    curl.exe -s https://api.moonshot.cn/v1/users/me/balance -H "Authorization: Bearer $env:MOONSHOT_API_KEY"
}

function moonshot_models {
    curl.exe -s https://api.moonshot.cn/v1/models -H "Authorization: Bearer $env:MOONSHOT_API_KEY"
}

#region conda initialize
# !! Contents within this block are managed by 'conda init' !!
(& "~\scoop\apps\miniconda3\current\Scripts\conda.exe" "shell.powershell" "hook") | Out-String | Invoke-Expression
#endregion

Invoke-Expression (&starship init powershell)
# open history suggestion
Import-Module PSReadLine
Set-PSReadLineOption -PredictionSource History

