#!/bin/python3

from ambient_api.ambientapi import AmbientAPI
import time
import os

api = AmbientAPI()

time.sleep(1.1) # sleep for over a second to avoid rate limit
devices = api.get_devices()
if len(devices) == 0:
	print("no devices found!")
	os.exit(1)
device = devices[0]

time.sleep(1.1) # sleep for over a second to avoid rate limit

data = device.get_data()
nowOutF = device.last_data['tempf']
nowInF  = device.last_data['tempinf']
minOutF = data[0]['tempf']
minInF  = data[0]['tempinf']
maxOutF = data[0]['tempf']
maxInF  = data[0]['tempinf']
for d in data:
	if d['tempf'] > maxOutF:
		maxOutF = d['tempf']
	if d['tempf'] < minOutF:
		minOutF = d['tempf']
	if d['tempinf'] > maxInF:
		maxInF = d['tempinf']
	if d['tempinf'] < minInF:
		minInF = d['tempinf']
rainDaily = data[0]['dailyrainin']
rainEvent = data[0]['eventrainin']
rainWeekly = data[0]['weeklyrainin']
rainMonthly = data[0]['monthlyrainin']

print("Outside Temp (Now, Max, Min):", nowOutF, maxOutF, minOutF)
print("Inside  Temp (Now, Max, Min):", nowInF,  maxInF,  minInF )
print("Rain: (event, daily, weekly, monthly):",
	 rainEvent, rainDaily, rainWeekly, rainMonthly)

