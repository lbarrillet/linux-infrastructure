
Set-PowerCLIConfiguration -InvalidCertificateAction Prompt -Confirm:$false
Connect-VIServer <vcenter_name>

$nom = Read-Host "Nom de la VM"
$ip = Read-Host "ip au format xxxx.xxxx.xxxx.xxxx"
$gw = Read-Host "Gateway au format xxxx.xxxx.xxxx.xxxx"
$subm = Read-Host "Sub Mask au format xxxx.xxxx.xxxx.xxxx"

$capacity = Read-Host "Taille du disque en GO, mininum 20 (ex: 20)"
$cpu = Read-Host "Nombre de CPU"
$ram = Read-Host "Nombre de RAM en GO (ex: 4)"


Get-Cluster | Format-Table -AutoSize

$cluster = Read-Host "Nom du cluster (selectionnez le Name)"

Get-Cluster -Name $cluster | Get-VMHost | Format-Table -AutoSize

$esxi = Read-Host "Nom de l'esxi (selectionnez le Name)"

Get-VMHost -Name $esxi | Get-Datastore | Select Name, Id, FreeSpaceGB, CapacityGB | Format-Table -AutoSize

$datastore = Read-Host "Nom du datastore (selectionnez le Name)"

Get-Folder -Type VM | Select Name, Parent | Format-Table -AutoSize

$folder = Read-Host "Nom du folder (selectionnez le Name)"

$src  = Get-VM -Id 'VirtualMachine-vm-429074'
$spec = New-OSCustomizationSpec -OSCustomizationSpec (Get-OSCustomizationSpec -Name 'name') `
        -Name "tmp-$nom" -Type NonPersistent
$spec | Get-OSCustomizationNicMapping | Set-OSCustomizationNicMapping `
        -IpMode UseStaticIP -IpAddress $ip -SubnetMask $subm -DefaultGateway $gw

New-VM -Name $nom -VM $src `
       -VMHost (Get-VMHost -Name $esxi) `
       -Datastore (Get-Datastore -Name $datastore) `
       -Location (Get-Folder -Name $folder) `
       -OSCustomizationSpec $spec

Get-VM -Name $nom | Get-HardDisk | Select-Object -First 1 | Set-HardDisk -CapacityGB $capacity

Get-VM -Name $nom | Set-VM -NumCpu $cpu

Get-VM -Name $nom | Set-VM -MemoryGB $ram

Get-VM -Name $nom | Get-VMHost | Get-VirtualPortGroup | Select-Object Name, VLanId | Format-Table -AutoSize | Out-Host

Start-Sleep -Seconds 30

$switch = Read-Host "Nom du vswitch (selectionnez le nom)"
Get-VM -Name $nom | Get-NetworkAdapter | Set-NetworkAdapter -NetworkName $switch

Get-VM -Name $nom | Start-VM
