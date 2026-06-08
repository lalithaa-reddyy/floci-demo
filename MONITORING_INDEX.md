# Monitoring & Debugging - Complete Index

## 📚 Documentation Files (Read These First)

### 🎯 Start Here
1. **SETUP_SUMMARY.md** ⭐ START HERE
   - Overview of what was configured
   - Quick start instructions
   - Checklist for verification
   - Common tasks and troubleshooting

2. **MONITORING_README.md** 📖 MAIN GUIDE
   - Comprehensive monitoring overview
   - All options explained
   - Use cases and walkthrough
   - Performance tips

### 📖 Reference Guides
3. **COMMANDS_REFERENCE.md** 🔍 COMPLETE REFERENCE
   - 100+ commands organized by service
   - Copy-paste ready commands
   - Examples for each service
   - Advanced queries and filters

4. **DEMO_MONITORING_GUIDE.md** 🚀 DEMO WALKTHROUGH
   - Step-by-step demo instructions
   - Order flow explanation
   - Common issues & debugging
   - Performance tips

5. **QUICK_COMMANDS.txt** ⚡ CHEAT SHEET
   - Quick reference card
   - Most common commands
   - One-liners for quick checks
   - Aliases for shortcuts

---

## 🛠️ Tools & Scripts

### Monitoring Scripts
```bash
bash monitor-all.sh              # Full automated report (EASIEST)
bash monitor-interactive.sh      # Interactive menu (MOST FLEXIBLE)
bash demo-test.sh                # Send test order
```

### Existing Scripts (Updated)
```bash
docker-compose up -d              # Start services
bash init-scripts/01-setup.sh      # Initialize AWS resources
bash deploy.sh                     # Deploy Lambda functions
bash test_pipeline.sh              # Run tests
```

---

## 🎯 Quick Start Path

### For First-Time Setup
1. Read: **SETUP_SUMMARY.md**
2. Run: `docker-compose up -d`
3. Run: `bash init-scripts/01-setup.sh`
4. Run: `bash deploy.sh`
5. Verify: `bash monitor-all.sh`

### For Testing
1. Run: `bash demo-test.sh`
2. Monitor: `bash monitor-all.sh`
3. Check Email: lreddy1@evoketechnologies.com

### For Troubleshooting
1. See: **COMMANDS_REFERENCE.md**
2. Run: `bash monitor-interactive.sh`
3. Or use specific commands from **QUICK_COMMANDS.txt**

---

## 📖 Documentation by Use Case

### "I want a complete overview"
→ Read: **SETUP_SUMMARY.md**  
→ Run: `bash monitor-all.sh`

### "I want to send a test order"
→ Run: `bash demo-test.sh`  
→ Check: Email inbox

### "I want to check a specific service"
→ Run: `bash monitor-interactive.sh`  
→ Or use: Commands from **COMMANDS_REFERENCE.md**

### "I want to debug an issue"
→ See: Troubleshooting section in **MONITORING_README.md**  
→ Use: `bash monitor-interactive.sh`  
→ Or: Commands from **COMMANDS_REFERENCE.md**

### "I want to learn the system"
→ Read: **DEMO_MONITORING_GUIDE.md**  
→ Run: `bash demo-test.sh`  
→ Explore: `bash monitor-interactive.sh`

### "I need a quick reference"
→ Use: **QUICK_COMMANDS.txt**

---

## 🚀 Typical Workflow

```
1. Setup
   docker-compose up -d
   bash init-scripts/01-setup.sh
   bash deploy.sh
   
2. Verify
   bash monitor-all.sh
   
3. Test
   bash demo-test.sh
   
4. Monitor
   bash monitor-all.sh
   or
   bash monitor-interactive.sh
   
5. Debug (if needed)
   aws logs tail /aws/lambda/order-fulfillment --follow
   or use commands from COMMANDS_REFERENCE.md
```

---

## 📊 What Each Tool Shows

### monitor-all.sh (Automated Report)
Shows all services in one report:
- ✓ DynamoDB Orders
- ✓ S3 Receipts
- ✓ SQS Queue Status
- ✓ SNS Topic & Subscriptions
- ✓ Kinesis Events
- ✓ Lambda Functions
- ✓ CloudWatch Logs
- ✓ API Gateway

**Best for**: Demo presentations, quick verification, final checks

### monitor-interactive.sh (Interactive Menu)
23 options for detailed exploration:
- View order counts
- List all orders
- Check specific orders
- View receipts
- Monitor queues
- Check subscriptions
- View logs
- Test API endpoints
- And more...

**Best for**: Debugging, learning, exploration

### COMMANDS_REFERENCE.md (Manual Commands)
100+ copy-paste ready commands:
- By service (DynamoDB, S3, SQS, SNS, Kinesis, Lambda, etc.)
- With examples
- With explanations
- Advanced queries

**Best for**: Integration with other tools, scripting, specific needs

---

## 📝 Configuration Changes Made

### Files Modified
1. **init-scripts/01-setup.sh**
   - Added SNS email subscription for lreddy1@evoketechnologies.com

2. **deploy.sh**
   - Added SNS Topic ARN retrieval
   - Added TOPIC_ARN environment variable to Lambda functions
   - Added other environment variables (TABLE_NAME, BUCKET_NAME, STREAM_NAME)

3. **test_pipeline.sh**
   - Added SNS topic verification test
   - Renumbered subsequent tests

### New Files Created
1. **SETUP_SUMMARY.md** - Setup overview and checklist
2. **MONITORING_README.md** - Main monitoring guide
3. **COMMANDS_REFERENCE.md** - Complete command reference
4. **DEMO_MONITORING_GUIDE.md** - Demo walkthrough
5. **QUICK_COMMANDS.txt** - Quick reference card
6. **MONITORING_INDEX.md** - This file
7. **monitor-all.sh** - Automated monitoring script
8. **monitor-interactive.sh** - Interactive monitoring script

---

## ✅ Verification Checklist

After setup, verify these work:

- [ ] `bash monitor-all.sh` - Full report shows all services
- [ ] `bash monitor-interactive.sh` - Interactive menu works
- [ ] `bash demo-test.sh` - Can send test order
- [ ] Email subscription - Confirmation email received
- [ ] DynamoDB - Orders appear after sending test order
- [ ] S3 - Receipts appear after orders processed
- [ ] SNS - Email notifications received
- [ ] Kinesis - Events appear in stream
- [ ] CloudWatch - Logs show successful execution

---

## 🔗 File Relationships

```
MONITORING_INDEX.md (YOU ARE HERE)
├── SETUP_SUMMARY.md
│   └── Quick start, checklist, common tasks
├── MONITORING_README.md
│   ├── Comprehensive guide
│   └── Use cases and troubleshooting
├── DEMO_MONITORING_GUIDE.md
│   └── Step-by-step demo walkthrough
├── COMMANDS_REFERENCE.md
│   └── 100+ commands organized by service
├── QUICK_COMMANDS.txt
│   └── Quick reference card
├── monitor-all.sh
│   └── Automated comprehensive report
└── monitor-interactive.sh
    └── Interactive menu-driven monitor
```

---

## 🎯 One-Minute Quick Start

```bash
# 1. Start everything
docker-compose up -d
bash init-scripts/01-setup.sh
bash deploy.sh

# 2. Verify setup
bash monitor-all.sh

# 3. Send test order
bash demo-test.sh

# 4. Check results
bash monitor-all.sh

# 5. Check email
# Look for notification at lreddy1@evoketechnologies.com
```

---

## 📞 Quick Help

**Q: What command should I run to see everything?**
A: `bash monitor-all.sh`

**Q: I want to explore specific services?**
A: `bash monitor-interactive.sh`

**Q: I need a specific command?**
A: Check `COMMANDS_REFERENCE.md`

**Q: How do I send a test order?**
A: `bash demo-test.sh`

**Q: How do I check email notifications?**
A: Look for email from AWS SNS at lreddy1@evoketechnologies.com

**Q: Where's the troubleshooting guide?**
A: See **MONITORING_README.md** or **DEMO_MONITORING_GUIDE.md**

---

## 📊 Service Summary

| Service | Check Command | View Data | Common Task |
|---------|---------------|-----------|------------|
| **DynamoDB** | `bash monitor-all.sh` | `aws dynamodb scan --table-name Orders --output table` | Count orders: `aws dynamodb scan --table-name Orders --select COUNT --query Count --output text` |
| **S3** | `bash monitor-all.sh` | `aws s3 ls s3://order-receipts --recursive` | View receipt: `aws s3 cp s3://order-receipts/[FILE] - \| python -m json.tool` |
| **SQS** | `bash monitor-interactive.sh` (option 8) | See COMMANDS_REFERENCE.md | Check messages: See QUICK_COMMANDS.txt |
| **SNS** | `bash monitor-interactive.sh` (option 11) | List subscriptions: See QUICK_COMMANDS.txt | Send test: See QUICK_COMMANDS.txt |
| **Kinesis** | `bash monitor-interactive.sh` (option 14) | Get events: See COMMANDS_REFERENCE.md | Monitor stream: See QUICK_COMMANDS.txt |
| **Lambda** | `bash monitor-all.sh` | List functions: `aws lambda list-functions --output table` | View logs: `aws logs tail /aws/lambda/order-fulfillment --follow` |
| **CloudWatch** | `bash monitor-all.sh` | View logs: See COMMANDS_REFERENCE.md | Follow logs: See QUICK_COMMANDS.txt |
| **API Gateway** | `bash monitor-interactive.sh` (option 19) | Get API details: See COMMANDS_REFERENCE.md | Test endpoint: See QUICK_COMMANDS.txt |

---

## 🎓 Learning Path

1. **Beginner**: Start with `bash monitor-all.sh`
2. **Intermediate**: Use `bash monitor-interactive.sh` to explore
3. **Advanced**: Reference `COMMANDS_REFERENCE.md` for custom queries
4. **Expert**: Create your own monitoring scripts

---

## 📝 File Purposes Summary

| File | Purpose | When to Use |
|------|---------|------------|
| SETUP_SUMMARY.md | Overview & quick start | First time setup |
| MONITORING_README.md | Comprehensive guide | Learn the system |
| COMMANDS_REFERENCE.md | Command reference | Look up specific commands |
| DEMO_MONITORING_GUIDE.md | Demo walkthrough | Understand the flow |
| QUICK_COMMANDS.txt | Quick reference | Quick lookup |
| MONITORING_INDEX.md | This file | Navigate documentation |
| monitor-all.sh | Automated report | Quick verification |
| monitor-interactive.sh | Interactive menu | Explore services |

---

## 🚀 Next Steps

1. Read **SETUP_SUMMARY.md**
2. Run `bash monitor-all.sh`
3. Run `bash demo-test.sh`
4. Check your email
5. Explore with `bash monitor-interactive.sh`
6. Use **COMMANDS_REFERENCE.md** as needed

---

## 📞 Support

For any question, check:
1. **SETUP_SUMMARY.md** - Checklist and quick answers
2. **MONITORING_README.md** - Troubleshooting section
3. **DEMO_MONITORING_GUIDE.md** - Common issues
4. **COMMANDS_REFERENCE.md** - Specific command help
5. **QUICK_COMMANDS.txt** - Quick reference

---

**Happy monitoring! 🎉**

*Start with SETUP_SUMMARY.md →*
