extends "res://rts/tests/factory2_scene.gd"
# The factory of T3 on the real map, window off the screen (brief 381):
#   auto/run.ps1 factory3_shots [two|upgrade|work|built|life|far|yard|crane]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
func _init():
	lo=2
	hi=3

# The portal in three places over the roof, the tower let down into the hatch, without energy, and the four colours.
func crane():
	sim.purses[0].tier=3
	var u=make()
	var b=u.body
	sim.rate=1.
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),11.5)
	await shot("crane_rest",60)
	for i in 4:
		b.set_color(i)
		await shot("t3_side_%d"%i,6)
	b.set_color(sim.color(0))
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		u.job.queue.append({"id":9300+int(hour=="night"),"hull":"mammoth","gun":"thunder","mod":0,"cost":0.,"time":14.})
		var seen={}
		var i=0
		while i<1800 and seen.size()<4:
			await process_frame
			i+=1
			if b.gate>0.: continue
			var tag=""
			if b.car<-1.1: tag="1_back"
			elif b.car>.7: tag="3_front"
			elif b.dip>1.18: tag="2_down"
			elif b.dip>.5 and b.dip<.8: tag="2_half"
			if tag!="" and not seen.has(tag):
				seen[tag]=[b.car,b.dip]
				await save("%s_crane_%s"%[hour,tag],"jpg")
		check("%s: the portal back, over the hatch with the tower down, front"%hour,seen.has("1_back") and seen.has("2_down") and seen.has("3_front"),str(seen))
		# without energy in the middle of the way down
		i=0
		while i<900 and not (b.dip>.6 and b.gate<=0.):
			await process_frame
			i+=1
		sim.purses[0].reserve("test",999)
		await frames(3)
		var still=Vector2(b.car,b.dip)
		await shot("%s_crane_nopower"%hour,90)
		check("%s: without energy the crane stands as it was"%hour,not b.powered and Vector2(b.car,b.dip)==still,"car %.2f claw %.2f"%[b.car,b.dip])
		sim.purses[0].release("test")
		i=0
		while i<1800 and (not u.job.queue.is_empty() or b.gate<1.):
			await process_frame
			i+=1
		check("%s: the tank is out, the crane at rest"%hour,u.job.queue.is_empty() and b.dip==0.,"car %.2f"%b.car)
